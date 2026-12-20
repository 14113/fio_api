require 'nokogiri'
require 'tempfile'
require 'fio_api/version'
require 'fio_api/core_ext/try_path'
require 'fio_api/errors'
require 'fio_api/token'
require 'fio_api/base'
require 'fio_api/account'
require 'fio_api/transaction'
require 'fio_api/list'
require 'fio_api/request'
require 'fio_api/payment'
require 'fio_api/payments/status'
require 'fio_api/payments/domestic'
require 'fio_api/payments/xml/root'
require 'fio_api/payments/xml/item'
require 'fio_api/deserializers/helpers'
require 'fio_api/deserializers/list_response_deserializer'
require 'fio_api/deserializers/import_response_deserializer'

module FioAPI
  # Set API token for requests
  #
  # == Parameters:
  # token::
  #   Long string generated in Fio API banking application
  #
  # == Returns:
  #   Token
  #
  def self.token=(token)
    FioAPI::Request.token = token
  end

  # Get API token
  #
  # == Returns:
  #   Token from gem configuration
  #
  def self.token
    FioAPI::Request.token
  end
end
