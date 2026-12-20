module FioAPI
  # Gives a service its own API token, so that one process can work with more accounts
  module Token
    attr_writer :token

    # == Returns:
    #   Token given to this object, or FioAPI.token if it was not given any
    #
    # An empty token raises an error instead of falling back to FioAPI.token,
    # because that one may belong to a different account.
    #
    def token
      value = defined?(@token) ? @token : FioAPI.token
      raise FioAPI::MissingTokenError if value.to_s.strip.empty?

      value
    end
  end
end
