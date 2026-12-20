require_relative 'spec_helper'
require 'open3'
require 'rbconfig'

describe 'loading the gem on its own' do
  it 'builds payment xml without any other library being required first' do
    script = 'require "fio_api"; print FioAPI::Payments::Xml::Root.new([]).build'
    output, status = Open3.capture2e(RbConfig.ruby, '-I', File.expand_path('../lib', __dir__), '-e', script)

    expect(status).to be_success, output
    expect(output).to include '<Orders/>'
  end

  it 'should treat a malformed import response as not accepted' do
    script = <<~RUBY
      require "fio_api"
      require "webmock"
      include WebMock::API
      WebMock.enable!
      stub_request(:post, %r{/import/}).to_return(status: 200, body: "{bad", headers: { "Content-Type" => "application/json" })
      service = FioAPI::Payment.new(FioAPI::Payments::Domestic.new(amount: 1), token: "token")
      service.import
      print service.accepted?, " ", service.response.status.error_code
    RUBY
    output, status = Open3.capture2e(RbConfig.ruby, '-I', File.expand_path('../lib', __dir__), '-e', script)

    expect(status).to be_success, output
    expect(output).to eq 'false 500'
  end
end
