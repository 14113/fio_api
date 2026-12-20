require 'httparty'

module FioAPI
  class Request < FioAPI::Base
    include HTTParty

    base_uri 'https://fioapi.fio.cz/v1/rest/'
    # The API does not redirect, and following a redirect could send payments elsewhere
    follow_redirects false

    class << self
      # Default token for all requests
      attr_accessor :token
    end
  end
end
