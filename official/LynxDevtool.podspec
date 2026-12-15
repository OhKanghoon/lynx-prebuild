# frozen_string_literal: true

Pod::Spec.new do |s|
  s.name = 'LynxDevtool'
  s.version = File.read(File.join(__dir__, '..', 'LYNX_VERSION')).strip
  s.summary = 'Official LynxDevtool XCFramework, linked by the app from lynx-family releases.'
  s.homepage = 'https://github.com/lynx-family/lynx'
  s.license = { type: 'Apache-2.0' }
  s.author = 'lynx-family'
  s.source = { http: "https://github.com/lynx-family/lynx/releases/download/#{s.version}/LynxDevtool-#{s.version}.xcframework.zip" }
  s.platform = :ios, '15.0'
  # LynxService/Devtool compiles against Lynx headers only, so this spec vends nothing.
  # CocoaPods rejects an empty spec, hence the preserved podspec file.
  s.preserve_paths = 'LynxDevtool.podspec'
end
