require 'httparty'

module FioAPI
  class Request < FioAPI::Base
    include HTTParty

    base_uri 'https://fioapi.fio.cz/v1/rest/'

    class << self
      # Default token for all requests
      attr_accessor :token
    end
  end
end
