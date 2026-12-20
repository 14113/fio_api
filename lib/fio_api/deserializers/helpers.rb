require 'json'
require 'multi_xml'

module FioAPI
  # Helpers for reading a parsed response body safely, whatever shape it has
  module DeserializerHelpers
    # multi_xml 0.9 renamed MultiXml to MultiXML and kept the old name as an alias
    PARSE_ERRORS = [JSON::ParserError, (defined?(MultiXML) ? MultiXML : MultiXml)::ParseError].freeze

    private

    def nested_hash(hash, key)
      value = hash[key] if hash.is_a?(Hash)
      value if value.is_a?(Hash)
    end

    # The XML parser returns a repeated element as an array, and a single one as its value
    def as_array(value)
      [value].flatten.compact
    end
  end
end
