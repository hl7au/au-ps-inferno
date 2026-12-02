# frozen_string_literal: true

require_relative 'lib/au_ps_inferno/version'

Gem::Specification.new do |spec|
  spec.name          = 'au_ps_inferno'
  spec.version       = AUPSTestKit::VERSION
  spec.authors       = ['Ilya Beda', 'Pavel Rozhkov', 'Kyle Pettigrew']
  spec.email         = ['ilya@beda.software', 'pavel.r@beda.software', 'kyle.pettigrew@csiro.au']
  spec.summary       = 'AU PS Inferno Test Kit'
  spec.description   = 'AU PS Inferno Test Kit'
  spec.homepage      = 'https://github.com/hl7au/au-ps-inferno'
  spec.license       = 'Apache-2.0'
  spec.add_dependency 'inferno_core', '>= 1.4.4', '< 1.7'
  spec.add_dependency 'reverse_markdown', '~> 2.1'
  spec.add_dependency 'sanitize', '~> 6.1'
  spec.add_development_dependency 'database_cleaner-sequel', '~> 1.8'
  spec.add_development_dependency 'factory_bot', '~> 6.1'
  spec.add_development_dependency 'rspec', '~> 3.10'
  spec.add_development_dependency 'webmock', '~> 3.11'
  spec.required_ruby_version = Gem::Requirement.new('>= 3.3.6')
  spec.metadata['homepage_uri'] = spec.homepage
  spec.metadata['source_code_uri'] = spec.homepage
  spec.files = [
    Dir['lib/**/*.rb'],
    Dir['lib/**/*.json'],
    # ci-build.tgz is a local download for regenerating the ci-build suite, not a release input.
    Dir['lib/**/*.tgz'] - ['lib/au_ps_inferno/igs/ci-build.tgz'],
    Dir['lib/**/*.yaml'],
    Dir['lib/**/*.yml'],
    'LICENSE'
  ].flatten

  spec.require_paths = ['lib']
end
