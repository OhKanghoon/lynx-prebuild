# frozen_string_literal: true

Pod::Spec.new do |s|
  s.name = 'LynxServiceAPI'
  s.version = File.read(File.join(__dir__, '..', 'LYNX_VERSION')).strip
  s.summary = 'Official LynxServiceAPI XCFramework, linked by the app from lynx-family releases.'
  s.homepage = 'https://github.com/lynx-family/lynx'
  s.license = { type: 'Apache-2.0' }
  s.author = 'lynx-family'
  s.source = { http: "https://github.com/lynx-family/lynx/releases/download/#{s.version}/LynxServiceAPI-#{s.version}.xcframework.zip" }
  s.platform = :ios, '15.0'
  s.vendored_frameworks = %w[LynxServiceAPI].map { |name| "frameworks/#{name}.xcframework" }
end
