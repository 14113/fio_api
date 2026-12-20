module FioAPI
  module Payments
    # == Status class representing the Status entity
    #
    # status::
    #   Result sent by the bank: ok, warning, error or fatal. Nil if the bank did not process the import.
    # sum_credit, sum_debet::
    #   Nil if the import contains more currencies, use sums instead.
    #
    class Status < FioAPI::Base
      attr_accessor :status, :error_code, :id_instruction, :error_message, :sum_credit, :sum_debet
      attr_writer :id_instructions, :sums

      # == Returns:
      #   Array with ids of all created instructions
      def id_instructions
        @id_instructions || []
      end

      # == Returns:
      #   Hash with sums by currency, e.g. { 'CZK' => { credit: 0.0, debet: 100.0 } }
      def sums
        @sums || {}
      end
    end
  end
end
