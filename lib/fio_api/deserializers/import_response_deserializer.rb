require 'httparty'

module FioAPI
  # == ImportResponseDeserializer
  # Deserializer responsible for response json deserializing. Should construct object with status attributes.
  #
  class ImportResponseDeserializer < HTTParty::Parser
    attr_accessor :status

    # Parse json
    #
    # == Returns:
    #   Should return new deserialized object
    #
    def parse
      deserialize super
    rescue MultiXml::ParseError, JSON::ParserError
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
      return unexpected_response unless response_json && response_json['errorCode']

      ids = as_array(response_json['idInstruction']).map(&:to_i)
      sums = deserialize_sums(as_array(nested_hash(response_json, 'sums')&.fetch('sum', nil)))

      FioAPI::Payments::Status.new(
        status: response_json['status'],
        error_code: response_json['errorCode'].to_i,
        error_message: as_array(response_json['message']).join("\n"),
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
        [sum['id'], { credit: sum['sumCredit'].to_f, debet: sum['sumDebet'].to_f }]
      end
    end

    # Amounts in different currencies can not be added up, so there is no single sum for them
    def single_currency_sum(sums, type)
      return if sums.size > 1

      sums.empty? ? 0.0 : sums.values.first[type]
    end

    # The parser returns a repeated element as an array, and a single one as its value
    def as_array(value)
      [value].flatten.compact
    end

    def nested_hash(hash, key)
      value = hash[key] if hash.is_a?(Hash)
      value if value.is_a?(Hash)
    end
  end
end
