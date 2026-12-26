module FioAPI
  # Parent class of all errors raised by this gem
  class Error < StandardError
  end

  # Raised before a request is made when there is no API token to use
  class MissingTokenError < Error
    def initialize(message = 'Fio API token is not set')
      super
    end
  end

  # Raised when the API token contains characters that can not be used in a URL
  class InvalidTokenError < Error
    def initialize(message = 'Fio API token contains characters that can not be used in a URL')
      super
    end
  end

  # Raised when the parameters of a listing request can not be put into a URL
  class InvalidRequestError < Error
    def initialize(message = 'Fio API request could not be built from the given parameters')
      super
    end
  end

  # Raised when the bank accepts a listing request but does not return valid JSON
  class InvalidJsonResponse < Error
    def initialize(message = 'Invalid JSON response')
      super
    end
  end

  # Raised when it is not known whether the bank accepted an import of payments, e.g. because of a timeout,
  # an HTTP error or an unreadable response.
  #
  # The bank may have accepted the payments, so they must not be sent again before checking them there.
  # The error exposes neither the payments, the response nor the original error, which could contain the token.
  class UnknownImportResultError < Error
    attr_reader :http_status

    # == Parameters:
    # http_status::
    #   HTTP status of the response, nil if there was none
    # reason::
    #   Name of the error that interrupted the request, nil if the bank responded
    #
    def initialize(http_status: nil, reason: nil)
      @http_status = http_status
      super("The result of the import is unknown (#{describe(http_status) || reason || 'no response'}). " \
            'The bank may have accepted the payments, check them in Fio internet banking before sending them again')
    end

    private

    def describe(http_status)
      case http_status
      when nil then nil
      when 200..299 then "HTTP #{http_status} without a clear result"
      when 500 then 'HTTP 500, which can also mean an invalid token'
      else "HTTP #{http_status}"
      end
    end
  end

  # Raised when the bank responds to a listing request with an HTTP error.
  #
  # The error does not expose the request, because its URL contains the API token.
  class ResponseError < Error
    DEFAULT_MESSAGE = 'Fio API request failed, check that the request and the token are valid'.freeze

    attr_reader :http_status, :error_code

    # Build the error class matching the HTTP status
    #
    # == Parameters:
    # response::
    #   HTTParty::Response with an HTTP error
    #
    # == Returns:
    #   Instance of ResponseError or one of its subclasses
    #
    def self.from_response(response)
      result = Nokogiri::XML(response.body.to_s).at_xpath('/response/result')

      class_for(response.code).new(
        http_status: response.code,
        error_code: result&.at_xpath('errorCode')&.text&.to_i,
        message: result&.at_xpath('message')&.text
      )
    end

    def self.class_for(http_status)
      case http_status
      when 409 then RateLimitError
      when 413 then TooManyTransactionsError
      when 422 then HistoryLockedError
      else ResponseError
      end
    end
    private_class_method :class_for

    # == Parameters:
    # http_status::
    #   HTTP status of the response
    # error_code::
    #   Error code from the response body, nil if the bank did not send any
    # message::
    #   Error message from the response body, nil if the bank did not send any
    #
    def initialize(http_status:, error_code: nil, message: nil)
      @http_status = http_status
      @error_code = error_code
      message = self.class::DEFAULT_MESSAGE if message.to_s.strip.empty?
      super("#{message} (HTTP #{http_status})")
    end
  end

  # The bank allows one request per token every 30 seconds
  class RateLimitError < ResponseError
    DEFAULT_MESSAGE = 'Fio API allows one request per token every 30 seconds'.freeze
  end

  # The bank returns at most 50 000 transactions per request
  class TooManyTransactionsError < ResponseError
    DEFAULT_MESSAGE = 'Fio API returns at most 50 000 transactions, request a shorter period'.freeze
  end

  # Transactions older than 90 days have to be unlocked in the internet banking first
  class HistoryLockedError < ResponseError
    DEFAULT_MESSAGE = 'Transactions older than 90 days have to be unlocked in Fio internet banking first'.freeze
  end
end
