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

  it 'should treat the result of a malformed import response as unknown' do
    script = <<~RUBY
      require "fio_api"
      require "webmock"
      include WebMock::API
      WebMock.enable!
      stub_request(:post, %r{/import/}).to_return(status: 200, body: "{bad", headers: { "Content-Type" => "application/json" })
      service = FioAPI::Payment.new(FioAPI::Payments::Domestic.new(amount: 1), token: "token")
      begin
        service.import
      rescue FioAPI::Error => e
        print e.class, " ", e.http_status
      end
    RUBY
    output, status = Open3.capture2e(RbConfig.ruby, '-I', File.expand_path('../lib', __dir__), '-e', script)

    expect(status).to be_success, output
    expect(output).to eq 'FioAPI::UnknownImportResultError 200'
  end
end
