require_relative '../../spec_helper'

describe 'deprecated try_path' do
  before { FioAPI::TryPath.instance_variable_set(:@warned, false) }

  it 'should still return the value on the path' do
    expect { expect({ 'key1' => { 'key2' => 'value' } }.try_path('key1', 'key2')).to eq 'value' }.to output.to_stderr
  end

  it "should still return nil if can't find key" do
    expect { expect({}.try_path('key1', 'key2')).to be_nil }.to output.to_stderr
    expect { expect(nil.try_path('key1')).to be_nil }.not_to output.to_stderr
  end

  it 'should warn once with the location of the caller' do
    expect { nil.try_path('key') }.to output(/try_path_spec\.rb:\d+: warning: .*use Hash#dig instead/).to_stderr
    expect { {}.try_path('key') }.not_to output.to_stderr
  end
end
