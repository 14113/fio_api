require 'httparty'

module FioAPI
  # == ImportResponseDeserializer
  # Deserializer responsible for response json deserializing. Should construct object with status attributes.
  #
  class ImportResponseDeserializer < HTTParty::Parser
    include FioAPI::DeserializerHelpers

    attr_accessor :status

    # Parse json
    #
    # Parsers raise various errors for a broken body, and all of them mean an unexpected response.
    #
    # == Returns:
    #   Should return new deserialized object
    #
    def parse
      deserialize super
    rescue StandardError
      deserialize nil
    end

    # Deserialize json
    #
    # == Parameters:
    # hash::
    #   Hash returned from payments request.
    #
    # == Returns:
    #   New object with status attributes
    #
    def deserialize(json)
      self.status = deserialize_import(nested_hash(nested_hash(json, 'responseImport'), 'result'))
      self
    end

    private

    # Deserialize import of payments
    # == Parameters:
    # response_json::
    #   Hash with informations about payments
    # == Returns:
    #   Status
    def deserialize_import(response_json)
      error_code = integer(response_json&.fetch('errorCode', nil))
      return unexpected_response unless error_code

      status = response_json['status']
      ids = as_array(response_json['idInstruction']).filter_map { |id| integer(id) }
      sums = deserialize_sums(as_array(nested_hash(response_json, 'sums')&.fetch('sum', nil)))

      FioAPI::Payments::Status.new(
        status: (status if status.is_a?(String)),
        error_code: error_code,
        error_message: as_array(response_json['message']).grep(String).join("\n"),
        id_instruction: ids.first.to_i,
        id_instructions: ids,
        sum_credit: single_currency_sum(sums, :credit),
        sum_debet: single_currency_sum(sums, :debet),
        sums: sums
      )
    end

    def unexpected_response
      FioAPI::Payments::Status.new(error_code: 500, error_message: 'Fio API returned an unexpected response')
    end

    # == Returns:
    #   Hash with sums by currency, e.g. { 'CZK' => { credit: 0.0, debet: 100.0 } }
    def deserialize_sums(sums_json)
      sums_json.grep(Hash).to_h do |sum|
        [sum['id'].to_s, { credit: amount(sum['sumCredit']), debet: amount(sum['sumDebet']) }]
      end
    end

    # Amounts in different currencies can not be added up, so there is no single sum for them
    def single_currency_sum(sums, type)
      return if sums.size > 1

      sums.empty? ? 0.0 : sums.values.first[type]
    end

    def integer(value)
      return value if value.is_a?(Integer)

      Integer(value, 10, exception: false) if value.is_a?(String)
    end

    def amount(value)
      value.is_a?(String) || value.is_a?(Numeric) ? value.to_f : 0.0
    end
  end
end
