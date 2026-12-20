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
    def import(body, status: 200, type: 'text/xml')
      stub_request(:post, "https://fioapi.fio.cz/v1/rest/import/?token=#{FioAPI.token}&type=xml")
        .to_return(status: status, body: body, headers: { 'Content-Type' => type })
      @service.import
      @service.response.status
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
      expect(@service).not_to be_success
    end

    {
      'a code that is not a number' => %w[abc error],
      'a fatal status with code 0' => %w[0 fatal],
      'code 0 without a status' => ['0', nil],
      'a repeated code' => ['0</errorCode><errorCode>0', 'ok']
    }.each do |name, (code, state)|
      it "should not be accepted for #{name}" do
        import(result("<errorCode>#{code}</errorCode>#{"<status>#{state}</status>" if state}"))

        expect(@service).not_to be_accepted
        expect(@service).not_to be_success
      end
    end

    it 'should not be accepted when the bank sends an error' do
      import(result('<errorCode>1</errorCode><status>error</status>'))

      expect(@service).not_to be_accepted
      expect(@service).not_to be_success
    end

    {
      'an HTML page' => ['<html>Maintenance</html>', 'text/html'],
      'a result without an error code' => ['<responseImport><result><status>error</status></result></responseImport>', 'text/xml'],
      'incomplete XML' => ['<responseImport><result>', 'text/xml'],
      'an empty body' => ['', 'text/xml']
    }.each do |name, (body, type)|
      it "should not be accepted when the bank returns #{name}" do
        status = import(body, type: type)

        expect(@service).not_to be_accepted
        expect(@service).not_to be_success
        expect(status).to have_attributes(error_code: 500, error_message: 'Fio API returned an unexpected response')
      end
    end

    it 'should report the HTTP status and reason when the bank refuses the request' do
      status = import('', status: 409)

      expect(@service).not_to be_success
      expect(status).to have_attributes(error_code: 409, error_message: /every 30 seconds/)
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

    @service.import
    expect(path).not_to be_nil
    expect(File.exist?(path)).to be false
  end

  it 'should not follow redirects that would send the payments elsewhere' do
    stub_request(:post, %r{/import/}).to_return(status: 307, headers: { 'Location' => 'http://example.com/' })

    @service.import
    expect(@service.response.status.error_code).to eq 307
    expect(@service).not_to be_accepted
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
