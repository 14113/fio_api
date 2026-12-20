module FioAPI
  # Gives a service its own API token, so that one process can work with more accounts
  module Token
    # Characters that can be put into a URL without escaping
    VALID_TOKEN = /\A[A-Za-z0-9\-._~]+\z/

    attr_writer :token

    # == Returns:
    #   Token given to this object, or FioAPI.token if it was not given any, without surrounding whitespace
    #
    # An empty token raises an error instead of falling back to FioAPI.token,
    # because that one may belong to a different account.
    #
    def token
      value = (defined?(@token) ? @token : FioAPI.token).to_s.strip
      raise FioAPI::MissingTokenError if value.empty?
      raise FioAPI::InvalidTokenError unless value.match?(VALID_TOKEN)

      value
    end

    # Keep the token out of logs and error reports that show the object
    def inspect
      variables = instance_variables.map do |name|
        "#{name}=#{name == :@token ? '[FILTERED]' : instance_variable_get(name).inspect}"
      end
      "#<#{[self.class.name, *variables].join(' ')}>"
    end
  end
end
