# frozen_string_literal: true

require_relative 'lib/fio_api/version'

Gem::Specification.new do |spec|
  spec.name = 'fio_api'
  spec.version = FioAPI::VERSION
  spec.authors = ['Robin Bortlik', 'Adam Martinik']
  spec.email = 'a.martinik@gmail.com'

  spec.summary = 'API wrapper for FIO bank'
  spec.description = 'API wrapper for FIO bank'
  spec.homepage = 'https://github.com/14113/fio_api'
  spec.license = 'MIT'

  spec.metadata = {
    'source_code_uri' => spec.homepage,
    'bug_tracker_uri' => "#{spec.homepage}/issues",
    'changelog_uri' => "#{spec.homepage}/blob/master/CHANGELOG.md"
  }

  spec.required_ruby_version = '>= 3.3'

  spec.files = Dir.chdir(__dir__) { Dir['lib/**/*.rb'] + %w[CHANGELOG.md LICENSE.txt README.rdoc] }
  spec.extra_rdoc_files = %w[LICENSE.txt README.rdoc]
  spec.require_paths = ['lib']

  spec.add_dependency 'httparty', '>= 0.24', '< 1'
  spec.add_dependency 'multi_xml', '>= 0.5.2', '< 1'
  spec.add_dependency 'nokogiri', '>= 1.10', '< 2'
end
