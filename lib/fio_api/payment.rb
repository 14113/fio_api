module FioAPI
  # Base class for submit payments and waiting for authorization
  #
  # Uses FioAPI.token unless it gets its own one: FioAPI::Payment.new(payments, token: '...')
  class Payment
    include FioAPI::Token

    attr_accessor :request, :response, :payments

    GLOBAL_TOKEN = Object.new.freeze
    private_constant :GLOBAL_TOKEN

    def initialize(payments, token: GLOBAL_TOKEN)
      @payments = [payments].flatten
      self.token = token unless token.equal?(GLOBAL_TOKEN)
    end

    def path
      "/import/?token=#{token}&type=xml"
    end

    def import
      self.request ||= post_payments
      self.response ||= deserialize_response
      request
    end

    def success?
      response.status.error_code.zero? && response.status.status == 'ok'
    end

    # The bank also accepts payments with a warning, e.g. when the payment currency differs
    # from the account currency. Such an import is not a success?, but must not be sent again.
    def accepted?
      [0, 2].include?(response.status.error_code) && %w[ok warning].include?(response.status.status)
    end

    private

    def deserialize_response
      deserialized = request.parsed_response
      deserialized.status = http_error_status if deserialized.status.status.nil? && !request.code.between?(200, 299)
      deserialized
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
        FioAPI::Request.post(url, headers: headers, body: { 'file' => file }, parser: FioAPI::ImportResponseDeserializer)
      end
    end
  end
end
