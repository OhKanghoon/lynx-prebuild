# frozen_string_literal: true

Pod::Spec.new do |s|
  s.name = 'Lynx'
  s.version = File.read(File.join(__dir__, '..', 'LYNX_VERSION')).strip
  s.summary = 'Official Lynx core XCFrameworks, linked by the app from lynx-family releases.'
  s.homepage = 'https://github.com/lynx-family/lynx'
  s.license = { type: 'Apache-2.0' }
  s.author = 'lynx-family'
  s.source = { http: "https://github.com/lynx-family/lynx/releases/download/#{s.version}/Lynx-#{s.version}.xcframework.zip" }
  s.platform = :ios, '15.0'
  s.dependency 'LynxServiceAPI', s.version.to_s
  s.vendored_frameworks = %w[Lynx LynxBase].map { |name| "frameworks/#{name}.xcframework" }
end
