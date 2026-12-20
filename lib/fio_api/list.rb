module FioAPI
  # Base class for request to transactions listing and account information
  #
  # Uses FioAPI.token unless it gets its own one: FioAPI::List.new(token: '...')
  #
  # All requests raise FioAPI::ResponseError if the bank responds with an HTTP error.
  class List < FioAPI::Base
    include FioAPI::Token

    attr_accessor :request, :response

    # Allow request transactions in date range
    #
    # == Parameters:
    # from_date::
    #   Start date for transactions list
    # to_date::
    #   End date for transactions list
    #
    # == Returns:
    #   List insatnce with account info and transactions list
    #
    # https://fioapi.fio.cz/v1/rest/periods/(token)/(date_from)/(date_to)/transactions.(format)
    def by_date_range(from_date, to_date)
      fetch_and_deserialize_response("/periods/#{token}/#{date_segment(from_date)}/#{date_segment(to_date)}/transactions.json")
    end

    # Allow request transactions by listing_id and year
    #
    # == Parameters:
    # listing_id::
    #   Id of listing
    # year::
    #   Year when listing was provided
    #
    # == Returns:
    #   List insatnce with account info and transactions list
    #
    # https://fioapi.fio.cz/v1/rest/by-id/(token)/(year)/(id)/transactions.(format)
    def by_listing_id_and_year(listing_id, year)
      fetch_and_deserialize_response("/by-id/#{token}/#{segment(year)}/#{segment(listing_id)}/transactions.json")
    end

    # Allow request transactions from last request
    #
    # == Returns:
    #   List insatnce with account info and transactions list
    #
    # https://fioapi.fio.cz/v1/rest/last/(token)/transactions.(format)
    def from_last_fetch
      fetch_and_deserialize_response("/last/#{token}/transactions.json")
    end

    # Allow request to set last transaction_id
    #
    # == Parameters:
    # transaction_id::
    #   Id of transaction
    #
    # == Returns:
    #   List insatnce with account info and transactions list
    #
    # https://fioapi.fio.cz/v1/rest/set-last-id/(token)/(id)/
    def set_last_fetch_id(transaction_id)
      fetch_and_deserialize_response("/set-last-id/#{token}/#{segment(transaction_id)}/")
    end

    # Allow request to set last request date
    #
    # == Parameters:
    # date::
    #   Date when last request was provided
    #
    # == Returns:
    #   List insatnce with account info and transactions list
    #
    # https://fioapi.fio.cz/v1/rest/set-last-date/(token)/(rrrr-mm-dd)/
    def set_last_fetch_date(date)
      fetch_and_deserialize_response("/set-last-date/#{token}/#{date_segment(date)}/")
    end

    private

    # Create request object ot provided uri and instantiate list deserializer.
    # Request uri and deserialize response to response object with account info and transactions list.
    #
    # == Parameters:
    # args::
    #   Parts of uri
    #
    # == Returns:
    #   List insatnce with account info and transactions list
    #
    def fetch_and_deserialize_response(path)
      self.response = nil
      self.request = get(path)
      raise FioAPI::ResponseError.from_response(request) unless request.code.between?(200, 299)

      self.response = request.parsed_response
      request
    end

    def get(path)
      FioAPI::Request.get(path, parser: ListResponseDeserializer)
    rescue URI::InvalidURIError
      # The original error quotes the URL with the token, so it must not become the cause
      raise FioAPI::InvalidRequestError, cause: nil
    end

    # Dates and times become YYYY-MM-DD, as the API expects
    def date_segment(date)
      segment(date.respond_to?(:strftime) ? date.strftime('%Y-%m-%d') : date)
    end

    # Escape a value, so that it can not break the URL or change its path
    def segment(value)
      URI.encode_uri_component(value.to_s)
    end
  end
end
