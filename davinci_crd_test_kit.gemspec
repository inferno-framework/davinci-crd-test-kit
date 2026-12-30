require_relative 'lib/davinci_crd_test_kit/version'

Gem::Specification.new do |spec|
  spec.name          = 'davinci_crd_test_kit'
  spec.version       = DaVinciCRDTestKit::VERSION
  spec.authors       = ['Inferno Team']
  spec.summary       = 'DaVinci CRD Test Kit'
  spec.description   = 'DaVinci CRD Test Kit'
  spec.homepage      = 'https://github.com/inferno-framework/davinci-crd-test-kit'
  spec.license       = 'Apache-2.0'
  spec.add_dependency 'inferno_core', '~> 1.7', '>= 1.7.0'
  spec.add_dependency 'jwt', '~> 3.2'
  spec.add_dependency 'smart_app_launch_test_kit', '~> 1.0', '>= 1.0.2'
  spec.add_dependency 'tls_test_kit', '~> 1.0'
  spec.add_dependency 'us_core_test_kit', '~> 1.0'
  spec.required_ruby_version = Gem::Requirement.new('>= 3.3.6')
  spec.metadata['inferno_test_kit'] = 'true'
  spec.metadata['homepage_uri'] = spec.homepage
  spec.metadata['source_code_uri'] = spec.homepage
  spec.files = `[ -d .git ] && git ls-files -z lib config/presets execution_scripts LICENSE`.split("\x0")

  spec.require_paths = ['lib']
end
