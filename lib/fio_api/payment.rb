module FioAPI
  # Base class for submit payments and waiting for authorization
  #
  # An import has three possible results: the bank accepted the payments (accepted?), the bank rejected
  # them (rejected?), or the result is unknown and import raises FioAPI::UnknownImportResultError.
  #
  # Uses FioAPI.token unless it gets its own one: FioAPI::Payment.new(payments, token: '...')
  class Payment
    include FioAPI::Token

    attr_accessor :request, :response, :payments

    GLOBAL_TOKEN = Object.new.freeze
    private_constant :GLOBAL_TOKEN

    # HTTP errors that the Fio API documentation describes as a refused import: 404 for a wrong request and
    # 409 for requests sent too often. It uses 500 for an invalid token, but a failure inside the bank looks the same.
    REJECTED_HTTP_STATUSES = [404, 409].freeze
    private_constant :REJECTED_HTTP_STATUSES

    # Errors raised while connecting, so the payments have not been sent
    NOT_SENT_ERRORS = [Net::OpenTimeout, Errno::ECONNREFUSED, SocketError].freeze
    private_constant :NOT_SENT_ERRORS

    def initialize(payments, token: GLOBAL_TOKEN)
      @payments = [payments].flatten
      self.token = token unless token.equal?(GLOBAL_TOKEN)
    end

    def path
      "/import/?token=#{token}&type=xml"
    end

    # Send the payments to the bank
    #
    # Raises FioAPI::UnknownImportResultError if the bank may have accepted the payments, but its answer
    # got lost or does not say so. The same object then never sends the payments again, and success?,
    # accepted? and rejected? raise the same error.
    def import
      raise_unknown_result if @unknown_result

      self.request ||= post_payments
      self.response ||= deserialize_response
      request
    end

    # False does not mean that the bank rejected the payments, see accepted? and rejected?
    def success?
      status.error_code.zero? && status.status == 'ok'
    end

    # The bank also accepts payments with a warning, e.g. when the payment currency differs
    # from the account currency. Such an import is not a success?, but must not be sent again.
    def accepted?
      accepted_status?(status)
    end

    # The bank did not accept any of the payments, so they can be corrected and sent again.
    # Import raises an error for an unknown result, so a result that is not accepted was rejected.
    def rejected?
      !accepted?
    end

    private

    def status
      raise_unknown_result if @unknown_result

      response.status
    end

    def deserialize_response
      deserialized = request.parsed_response
      unknown_result(http_status: request.code) unless known_result?(deserialized.status)

      deserialized.status = http_error_status unless request.code.between?(200, 299) || rejected_status?(deserialized.status)
      @unknown_result = nil
      deserialized
    end

    # Only an answer that clearly says what happened to the payments is a result
    def known_result?(status)
      case request.code
      when 200..299 then accepted_status?(status) || rejected_status?(status)
      when *REJECTED_HTTP_STATUSES then !accepted_status?(status)
      else false
      end
    end

    def accepted_status?(status)
      [0, 2].include?(status.error_code) && %w[ok warning].include?(status.status)
    end

    def rejected_status?(status)
      ![0, 2].include?(status.error_code) && %w[error fatal].include?(status.status)
    end

    def unknown_result(**details)
      @unknown_result = FioAPI::UnknownImportResultError.new(**details)
      raise_unknown_result
    end

    # The original error can hold the response or the token, so it must not become the cause
    def raise_unknown_result
      raise @unknown_result, cause: nil
    end

    def http_error_status
      error = FioAPI::ResponseError.from_response(request)
      FioAPI::Payments::Status.new(error_code: error.http_status, error_message: error.message)
    end

    def headers
      {
        'Content-Type' => 'multipart/form-data',
        'boundary' => '-----------RubyMultipartPost'
      }
    end

    def xml
      FioAPI::Payments::Xml::Root.new(payments).build
    end

    # The XML is uploaded as a file, which is deleted right after the request
    def post_payments
      url = path
      content = xml
      Tempfile.create('fio', binmode: true) do |file|
        file.write(content)
        file.rewind
        post_file(url, file)
      end
    end

    # The result is unknown from the moment the request is made, even if something interrupts it,
    # until deserialize_response finds out what the bank answered.
    def post_file(url, file)
      @unknown_result = FioAPI::UnknownImportResultError.new
      FioAPI::Request.post(url, headers: headers, body: { 'file' => file }, parser: FioAPI::ImportResponseDeserializer)
    rescue *NOT_SENT_ERRORS
      @unknown_result = nil
      raise
    rescue StandardError => e
      unknown_result(reason: e.class.name)
    end
  end
end
