require 'httparty'

module FioAPI
  # == ListResponseDeserializer
  # Deserializer responsible for response json deserializing. Should construct object with account and transactions attributes.
  #
  class ListResponseDeserializer < HTTParty::Parser
    include FioAPI::DeserializerHelpers

    attr_accessor :account, :transactions

    # Parse json
    #
    # == Returns:
    #   Should return new deserialized object
    #
    def parse
      deserialize super
    rescue *PARSE_ERRORS
      raise FioAPI::InvalidJsonResponse
    end

    # Deserialize json
    #
    # == Parameters:
    # hash::
    #   Hash returned from list request.
    #
    # == Returns:
    #   New object with account and transactions attributes
    #
    def deserialize(json)
      statement = account_statement(json)
      self.account = deserialize_account(nested_hash(statement, 'info') || {})
      self.transactions = deserialize_transactions(nested_hash(statement, 'transactionList')&.fetch('transaction', nil))
      self
    end

    private

    # An empty body, e.g. after setting the last fetch, has no statement. Any other body must have one.
    # The body is not part of the error message, because it can contain account data.
    def account_statement(json)
      return if json.nil? || json == {}

      nested_hash(json, 'accountStatement') || raise(FioAPI::InvalidJsonResponse)
    end

    # Deserialize account info
    # == Parameters:
    # account_json::
    #   Hash with informations obout account
    # == Returns:
    #   Account object
    def deserialize_account(account_json)
      FioAPI::Account.new(
        account_id:       account_json['accountId'],
        bank_id:          account_json['bankId'],
        currency:         account_json['currency'],
        iban:             account_json['iban'],
        bic:              account_json['bic'],
        opening_balance:  account_json['openingBalance'],
        closing_balance:  account_json['closingBalance'],
        date_start:       account_json['dateStart'],
        date_end:         account_json['dateEnd'],
        year_list:        account_json['yearList'],
        id_list:          account_json['idList'],
        id_from:          account_json['idFrom'],
        id_to:            account_json['idTo'],
        id_last_download: account_json['idLastDownload']
      )
    end

    # Deserialize list of transactions
    # == Parameters:
    # transactions_json::
    #   Hash with informations obout transactions
    # == Returns:
    #   Array of transactions
    def deserialize_transactions(transactions_json)
      as_array(transactions_json).grep(Hash).map do |trans_json|
        FioAPI::Transaction.new(
          transaction_id: column_value(trans_json, 'column22'),
          date: column_value(trans_json, 'column0'),
          amount: column_value(trans_json, 'column1'),
          currency: column_value(trans_json, 'column14'),
          account: column_value(trans_json, 'column2'),
          account_name: column_value(trans_json, 'column10'),
          bank_code: column_value(trans_json, 'column3'),
          bank_name: column_value(trans_json, 'column12'),
          ks: column_value(trans_json, 'column4'),
          vs: column_value(trans_json, 'column5'),
          ss: column_value(trans_json, 'column6'),
          user_identification: column_value(trans_json, 'column7'),
          message_for_recipient: column_value(trans_json, 'column16'),
          transaction_type: column_value(trans_json, 'column8'),
          sender: column_value(trans_json, 'column9'),
          detail_info: column_value(trans_json, 'column18'),
          comment: column_value(trans_json, 'column25'),
          bic: column_value(trans_json, 'column26'),
          action_id: column_value(trans_json, 'column17')
        )
      end
    end

    def column_value(transaction_json, column)
      nested_hash(transaction_json, column)&.fetch('value', nil)
    end
  end
end
