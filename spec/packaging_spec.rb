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
end
