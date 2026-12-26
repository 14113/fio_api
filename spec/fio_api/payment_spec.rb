require_relative '../spec_helper'

describe FioAPI::Payment do
  let(:date) { '2018-06-15' }
  let(:amount) { 100.0 }
  before(:each) do
    @payment = FioAPI::Payments::Domestic.new(account_from: '11111111', currency: 'CZK', amount: amount, account_to: '22222222', bank_code: '3030', date: date)
    @service = FioAPI::Payment.new [@payment]
  end

  context 'payment with valid data' do
    it 'should make request' do
      VCR.use_cassette 'import', erb: true do
        expect(@service.import).to be_a HTTParty::Response
        expect(@service.request).to be_a HTTParty::Response
        expect(@service.response).to be_a FioAPI::ImportResponseDeserializer
        expect(@service.success?).to eq true
      end
    end

    it 'should build path' do
      expect(@service.path).to eq "/import/?token=#{FioAPI.token}&type=xml"
    end
  end

  context 'payment with old payment' do
    let(:date) { '2018-05-05' }
    it 'should make request' do
      VCR.use_cassette 'old_import', erb: true do
        expect(@service.import).to be_a HTTParty::Response
        expect(@service.request).to be_a HTTParty::Response
        expect(@service.response).to be_a FioAPI::ImportResponseDeserializer
        expect(@service.success?).to eq false
      end
    end

    it 'should build path' do
      expect(@service.path).to eq "/import/?token=#{FioAPI.token}&type=xml"
    end
  end

  context 'payment with wrong token' do
    let(:date) { '2018-05-05' }
    it 'should make request' do
      VCR.use_cassette 'wrong_token_import', erb: true do
        expect { @service.import }.to raise_error(FioAPI::UnknownImportResultError, /HTTP 500, which can also mean an invalid token/)
        expect(@service.request).to be_a HTTParty::Response
        expect(@service.response).to be_nil
      end
    end

    it 'should build path' do
      expect(@service.path).to eq "/import/?token=#{FioAPI.token}&type=xml"
    end
  end

  context 'payment with zero amount data' do
    let(:amount) { '' }
    it 'should make request' do
      VCR.use_cassette 'invalid_import', erb: true do
        expect(@service.import).to be_a HTTParty::Response
        expect(@service.request).to be_a HTTParty::Response
        expect(@service.response).to be_a FioAPI::ImportResponseDeserializer
        expect(@service.success?).to eq false
      end
    end

    it 'should build path' do
      expect(@service.path).to eq "/import/?token=#{FioAPI.token}&type=xml"
    end
  end

  context 'with a stubbed response' do
    def bank
      stub_request(:post, "https://fioapi.fio.cz/v1/rest/import/?token=#{FioAPI.token}&type=xml")
    end

    def stub_bank(body, status: 200, type: 'text/xml')
      bank.to_return(status: status, body: body, headers: { 'Content-Type' => type })
    end

    def import(body, **response)
      stub_bank(body, **response)
      @service.import
      @service.response.status
    end

    def expect_unknown_result(http_status: nil)
      unknown = raise_error(FioAPI::UnknownImportResultError) { |error| expect(error.http_status).to eq http_status }

      expect { @service.import }.to unknown
      expect { @service.success? }.to unknown
      expect { @service.accepted? }.to unknown
      expect { @service.rejected? }.to unknown
      expect { @service.import }.to unknown
      expect(@service.response).to be_nil
      expect(a_request(:post, %r{/import/})).to have_been_made.once
    end

    def result(xml)
      "<responseImport><result>#{xml}</result></responseImport>"
    end

    it 'should read repeated elements of an accepted import' do
      status = import(result('<errorCode>0</errorCode><idInstruction>1</idInstruction><idInstruction>2</idInstruction><status>ok</status>' \
                             '<message>First</message><message>Second</message><sums>' \
                             '<sum id="CZK"><sumCredit>0</sumCredit><sumDebet>1.5</sumDebet></sum>' \
                             '<sum id="EUR"><sumCredit>0</sumCredit><sumDebet>2.0</sumDebet></sum></sums>'))

      expect(@service).to be_success
      expect(status).to have_attributes(
        id_instruction: 1, id_instructions: [1, 2], error_message: "First\nSecond", sum_credit: nil, sum_debet: nil,
        sums: { 'CZK' => { credit: 0.0, debet: 1.5 }, 'EUR' => { credit: 0.0, debet: 2.0 } }
      )
    end

    it 'should be accepted when the bank only sends a warning' do
      import(result('<errorCode>2</errorCode><status>warning</status>'))

      expect(@service).to be_accepted
      expect(@service).not_to be_rejected
      expect(@service).not_to be_success
    end

    { 'an error' => %w[1 error], 'a syntax error' => %w[11 error], 'a fatal error' => %w[1 fatal] }.each do |name, (code, state)|
      it "should be rejected when the bank sends #{name}" do
        import(result("<errorCode>#{code}</errorCode><status>#{state}</status>"))

        expect(@service).to be_rejected
        expect(@service).not_to be_accepted
        expect(@service).not_to be_success
      end
    end

    {
      404 => /check that the request and the token are valid/,
      409 => /every 30 seconds/
    }.each do |http_status, message|
      it "should be rejected with the HTTP status and reason for HTTP #{http_status}" do
        status = import('<html></html>', status: http_status, type: 'text/html')

        expect(@service).to be_rejected
        expect(@service).not_to be_accepted
        expect(@service).not_to be_success
        expect(status).to have_attributes(error_code: http_status, error_message: message)
      end
    end

    it 'should keep the reason sent by the bank with a refused request' do
      status = import(result('<errorCode>11</errorCode><status>error</status><message>Reason</message>'), status: 404)

      expect(@service).to be_rejected
      expect(status).to have_attributes(error_code: 11, error_message: 'Reason')
    end

    accepted = '<responseImport><result><errorCode>0</errorCode><status>ok</status></result></responseImport>'
    rejected = '<responseImport><result><errorCode>1</errorCode><status>error</status></result></responseImport>'

    {
      'HTTP 502 with an HTML page' => [502, '<html>Bad Gateway</html>', 'text/html'],
      'HTTP 502 with a text' => [502, 'Bad Gateway', 'text/plain'],
      'HTTP 504 with an empty body' => [504, '', 'text/xml'],
      'HTTP 500 with a rejected result' => [500, rejected, 'text/xml'],
      'HTTP 503 with an accepted result' => [503, accepted, 'text/xml'],
      'HTTP 409 with an accepted result' => [409, accepted, 'text/xml'],
      'HTTP 400, which is not documented' => [400, '', 'text/xml'],
      'HTTP 408' => [408, '', 'text/xml'],
      'HTTP 413, which is documented only for listings' => [413, '', 'text/xml'],
      'HTTP 422, which is documented only for listings' => [422, '', 'text/xml'],
      'an HTML page' => [200, '<html>Maintenance</html>', 'text/html'],
      'an HTML page sent as XML' => [200, '<html>Maintenance</html>', 'text/xml'],
      'incomplete XML' => [200, '<responseImport><result>', 'text/xml'],
      'XML that the parser refuses' => [200, '<responseImport type="yaml">x</responseImport>', 'text/xml'],
      'bytes that are not valid UTF-8' => [200, "<responseImport>\xFF</responseImport>", 'text/xml;charset=UTF-8'],
      'malformed CSV' => [200, "\"a\nb", 'text/csv'],
      'an empty body' => [200, '', 'text/xml'],
      'a blank body' => [200, ' ', 'text/plain'],
      'no content' => [204, nil, 'text/xml'],
      'a result without an error code' => [200, '<responseImport><result><status>error</status></result></responseImport>', 'text/xml']
    }.each do |name, (http_status, body, type)|
      it "should raise an unknown result for #{name}" do
        stub_bank(body, status: http_status, type: type)

        expect_unknown_result(http_status: http_status)
      end
    end

    {
      'a code that is not a number' => %w[abc error],
      'a fatal status with code 0' => %w[0 fatal],
      'an error status with the code of a warning' => %w[2 error],
      'an ok status with the code of an error' => %w[1 ok],
      'an unknown status' => %w[1 pending],
      'code 0 without a status' => ['0', nil],
      'code 1 without a status' => ['1', nil],
      'a repeated code' => ['0</errorCode><errorCode>0', 'ok'],
      'a repeated status' => ['1', 'error</status><status>ok']
    }.each do |name, (code, state)|
      it "should raise an unknown result for #{name}" do
        stub_bank(result("<errorCode>#{code}</errorCode>#{"<status>#{state}</status>" if state}"))

        expect_unknown_result(http_status: 200)
      end
    end

    it 'should raise an unknown result for a response cut off anywhere' do
      (1...rejected.length).each do |length|
        stub_bank(rejected[0, length])

        expect { FioAPI::Payment.new(@payment).import }.to raise_error(FioAPI::UnknownImportResultError), rejected[0, length]
      end
    end

    [
      Net::ReadTimeout, Net::WriteTimeout, EOFError, Errno::ECONNRESET, Errno::EPIPE, OpenSSL::SSL::SSLError, Zlib::DataError
    ].each do |error_class|
      it "should raise an unknown result when the request fails with #{error_class}" do
        bank.to_raise(error_class)

        expect_unknown_result
        expect { @service.import }.to raise_error(/#{error_class}/)
      end
    end

    it 'should raise an unknown result after something interrupted the request' do
      bank.to_raise(Interrupt)
      expect { @service.import }.to raise_error(Interrupt)

      expect_unknown_result
    end

    [Net::OpenTimeout, Errno::ECONNREFUSED, SocketError].each do |error_class|
      it "should allow another import after #{error_class}, because nothing was sent" do
        bank.to_raise(error_class).then.to_return(status: 200, body: accepted, headers: { 'Content-Type' => 'text/xml' })

        expect { @service.import }.to raise_error(error_class)
        @service.import
        expect(@service).to be_success
      end
    end

    it 'should not send a finished import again' do
      import(rejected)
      @service.import

      expect(a_request(:post, %r{/import/})).to have_been_made.once
    end

    {
      'a malformed response' => ->(bank) { bank.to_return(status: 200, body: '<responseImport>response-secret', headers: { 'Content-Type' => 'text/xml' }) },
      'an HTTP error' => ->(bank) { bank.to_return(status: 500, body: '<response><result><message>response-secret</message></result></response>') },
      'a failed request' => ->(bank) { bank.to_raise(IOError.new("#{FioAPI.token} payment-secret response-secret")) }
    }.each do |name, respond|
      it "should not expose the token, the payments or the response in the error for #{name}" do
        @payment.comment = 'payment-secret'
        respond.call(bank)

        expect { @service.import }.to raise_error(FioAPI::UnknownImportResultError) do |error|
          exposed = [error.full_message, error.inspect, *error.instance_variables.map { |variable| error.instance_variable_get(variable).inspect }].join
          expect(exposed).not_to include(FioAPI.token)
          expect(exposed).not_to match(/payment-secret|response-secret/)
          expect(error.cause).to be_nil
        end
      end
    end
  end

  it 'should delete the uploaded file after the request' do
    stub_request(:post, %r{/import/}).to_return(status: 200, body: '')
    path = nil
    allow(Tempfile).to receive(:create).and_wrap_original do |create, *args, **options, &block|
      create.call(*args, **options) do |file|
        path = file.path
        block.call(file)
      end
    end

    expect { @service.import }.to raise_error(FioAPI::UnknownImportResultError)
    expect(path).not_to be_nil
    expect(File.exist?(path)).to be false
  end

  it 'should not follow redirects that would send the payments elsewhere' do
    stub_request(:post, %r{/import/}).to_return(status: 307, headers: { 'Location' => 'http://example.com/' })

    expect { @service.import }.to raise_error(FioAPI::UnknownImportResultError) { |error| expect(error.http_status).to eq 307 }
    expect(a_request(:post, 'http://example.com/')).not_to have_been_made
  end

  it 'should send the import with its own token' do
    service = FioAPI::Payment.new(@payment, token: 'own')
    expect(service.path).to eq '/import/?token=own&type=xml'
  end

  it 'should use the global token set after it was created' do
    FioAPI.token = 'changed'
    expect(@service.path).to eq '/import/?token=changed&type=xml'
  end

  it 'should reject unknown options instead of using the global token' do
    expect { FioAPI::Payment.new(@payment, tokne: 'own') }.to raise_error(ArgumentError)
  end

  it 'should raise an error when its own token is empty' do
    expect { FioAPI::Payment.new(@payment, token: nil).import }.to raise_error(FioAPI::MissingTokenError)
  end
end
