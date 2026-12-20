require 'httparty'

module FioAPI
  # == ListResponseDeserializer
  # Deserializer responsible for response json deserializing. Should construct object with account and transactions attributes.
  #
  class ListResponseDeserializer < HTTParty::Parser
    attr_accessor :account, :transactions

    # Parse json
    #
    # == Returns:
    #   Should return new deserialized object
    #
    def parse
      deserialize super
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
      raise FioAPI::InvalidJsonResponse, json if json.is_a?(String)

      self.account = deserialize_account(json&.dig('accountStatement', 'info') || {})
      self.transactions = deserialize_transactions(json&.dig('accountStatement', 'transactionList', 'transaction'))
      self
    end

    private

    # Deserialize account info
    # == Parameters:
    # account_json::
    #   Hash with informations obout account
    # == Returns:
    #   Account object
    def deserialize_account(account_json)
      FioAPI::Account.new(
        account_id:       account_json.dig('accountId'),
        bank_id:          account_json.dig('bankId'),
        currency:         account_json.dig('currency'),
        iban:             account_json.dig('iban'),
        bic:              account_json.dig('bic'),
        opening_balance:  account_json.dig('openingBalance'),
        closing_balance:  account_json.dig('closingBalance'),
        date_start:       account_json.dig('dateStart'),
        date_end:         account_json.dig('dateEnd'),
        year_list:        account_json.dig('yearList'),
        id_list:          account_json.dig('idList'),
        id_from:          account_json.dig('idFrom'),
        id_to:            account_json.dig('idTo'),
        id_last_download: account_json.dig('idLastDownload')
      )
    end

    # Deserialize list of transactions
    # == Parameters:
    # transactions_json::
    #   Hash with informations obout transactions
    # == Returns:
    #   Array of transactions
    def deserialize_transactions(transactions_json)
      Array(transactions_json).map do |trans_json|
        FioAPI::Transaction.new(
          transaction_id: trans_json.dig('column22', 'value'),
          date: trans_json.dig('column0', 'value'),
          amount: trans_json.dig('column1', 'value'),
          currency: trans_json.dig('column14', 'value'),
          account: trans_json.dig('column2', 'value'),
          account_name: trans_json.dig('column10', 'value'),
          bank_code: trans_json.dig('column3', 'value'),
          bank_name: trans_json.dig('column12', 'value'),
          ks: trans_json.dig('column4', 'value'),
          vs: trans_json.dig('column5', 'value'),
          ss: trans_json.dig('column6', 'value'),
          user_identification: trans_json.dig('column7', 'value'),
          message_for_recipient: trans_json.dig('column16', 'value'),
          transaction_type: trans_json.dig('column8', 'value'),
          sender: trans_json.dig('column9', 'value'),
          detail_info: trans_json.dig('column18', 'value'),
          comment: trans_json.dig('column25', 'value'),
          bic: trans_json.dig('column26', 'value'),
          action_id: trans_json.dig('column17', 'value')
        )
      end
    end
  end
end
