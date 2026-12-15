# frozen_string_literal: true

require 'cocoapods'
require 'digest'
require 'fileutils'
require 'json'
require 'open-uri'
require 'pathname'
require 'shellwords'
require 'xcodeproj'

module Release
  extend self

  ROOT = File.expand_path(__dir__)
  BUILD_SCRIPT = File.join(ROOT, 'build_xcframeworks.sh')
  OUTPUT_DIR = File.join(ROOT, 'output')
  XCFRAMEWORK_DIR = File.join(OUTPUT_DIR, 'xcframeworks')
  ARTIFACT_DIR = File.join(OUTPUT_DIR, 'release', 'artifacts')

  # Every XCFramework the build produces is released, so adding a source pod to
  # the Podfile is enough to add it to the release. This glob is deliberately not
  # the thing that decides completeness -- build_xcframeworks.sh asserts its output
  # against the pods CocoaPods compiles and fails the build on any mismatch, so by
  # the time we get here the directory is already known to hold exactly that set.
  def frameworks
    ensure_xcframework_dir!
    names = Dir.glob(File.join(XCFRAMEWORK_DIR, '*.xcframework'))
                .map { |path| File.basename(path, '.xcframework') }
                .sort
    raise "No XCFrameworks found in #{XCFRAMEWORK_DIR}" if names.empty?

    names
  end

  def ensure_dirs!
    FileUtils.mkdir_p(ARTIFACT_DIR)
  end

  def build_script
    BUILD_SCRIPT
  end

  def ensure_framework!(name)
    path = File.join(XCFRAMEWORK_DIR, "#{name}.xcframework")
    raise "XCFramework not found: #{path}" unless Dir.exist?(path)

    path
  end

  def ensure_xcframework_dir!
    raise "XCFramework directory not found: #{XCFRAMEWORK_DIR}" unless Dir.exist?(XCFRAMEWORK_DIR)
  end

  def artifact_zip_path(name)
    File.join(ARTIFACT_DIR, "#{name}.xcframework.zip")
  end

  # Takes the command as separate arguments so it is exec'd directly instead of
  # going through /bin/sh. Framework names come from directory names in the build
  # archive, so they must never be interpolated into a shell string.
  def run!(*command)
    printable = command.shelljoin
    puts "→ #{printable}"
    raise "Command failed: #{printable}" unless system(*command)
  end

  def zip_framework(name)
    ensure_dirs!
    source = ensure_framework!(name)
    destination = artifact_zip_path(name)
    FileUtils.rm_f(destination)
    run!('ditto', '-c', '-k', '--sequesterRsrc', '--keepParent', source, destination)
    destination
  end

  def print_artifact_summary!
    puts 'Prepared XCFramework artifacts:'
    frameworks.each do |name|
      puts "- #{name}: #{artifact_zip_path(name)}"
    end
  end
end

# The core frameworks the app links come from lynx-family's own release. They are
# downloaded here only so the pods built in this repo compile against the exact
# headers of the binaries they will be linked with; they are never re-released.
module OfficialFrameworks
  extend self

  ROOT = File.join(Release::ROOT, 'official')
  FRAMEWORKS_DIR = File.join(ROOT, 'frameworks')
  DOWNLOAD_DIR = File.join(ROOT, 'downloads')

  # Every framework vended by a podspec under official/, so adding one to a podspec
  # is enough to have it downloaded.
  def names
    Dir.glob(File.join(ROOT, '*.podspec')).sort.flat_map do |path|
      Array(Pod::Specification.from_file(path).attributes_hash['vendored_frameworks'])
    end.map { |path| File.basename(path, '.xcframework') }
  end

  def version
    File.read(File.join(Release::ROOT, 'LYNX_VERSION')).strip
  end

  # lynx-spm publishes the checksum of every release asset next to its URL.
  def artifacts
    url = "https://raw.githubusercontent.com/lynx-family/lynx-spm/#{version}/spm/PackageArtifacts.json"
    JSON.parse(URI.parse(url).open(&:read)).fetch('artifacts').to_h { |artifact| [artifact.fetch('target'), artifact] }
  end

  def fetch!
    FileUtils.mkdir_p([FRAMEWORKS_DIR, DOWNLOAD_DIR])
    published = artifacts
    names.each do |name|
      artifact = published.fetch(name) { raise "#{name} is not published in lynx-spm #{version}" }
      zip = File.join(DOWNLOAD_DIR, artifact.fetch('file'))
      Release.run!('curl', '--fail', '--location', '--silent', '--show-error', '--output', zip, artifact.fetch('url')) unless File.exist?(zip)
      actual = Digest::SHA256.file(zip).hexdigest
      raise "Checksum mismatch for #{zip}: expected #{artifact.fetch('checksum')}, got #{actual}" unless actual == artifact.fetch('checksum')

      FileUtils.rm_rf(File.join(FRAMEWORKS_DIR, "#{name}.xcframework"))
      Release.run!('ditto', '-x', '-k', zip, FRAMEWORKS_DIR)
    end
  end
end

module ProjectSetup
  extend self

  PROJECT_NAME = 'LynxPrebuild'
  PROJECT_PATH = File.join(Release::ROOT, "#{PROJECT_NAME}.xcodeproj")

  def project_exists?
    Dir.exist?(PROJECT_PATH)
  end

  def create_project!
    if project_exists?
      puts "Xcode project already exists at #{PROJECT_PATH}"
      return PROJECT_PATH
    end

    project = Xcodeproj::Project.new(PROJECT_PATH)
    project.new_target(:application, PROJECT_NAME, :ios)
    project.save
    puts "Created Xcode project at #{PROJECT_PATH}"
    PROJECT_PATH
  end

  def install_pods!
    Release.run!('bundle', 'exec', 'pod', 'install')
  end
end

namespace :official do
  desc 'Download the official Lynx core XCFrameworks the pods compile against'
  task :fetch do
    OfficialFrameworks.fetch!
  end
end

namespace :setup do
  desc 'Create LynxPrebuild.xcodeproj'
  task :project do
    ProjectSetup.create_project!
  end

  desc 'Install CocoaPods dependencies'
  task pods: [:project, 'official:fetch'] do
    ProjectSetup.install_pods!
  end

  task all: :pods
end

namespace :build do
  desc 'Build XCFrameworks using Pods-LynxPrebuild scheme'
  task xcframeworks: 'setup:pods' do
    Release.run!('bash', Release.build_script)
  end
end

namespace :package do
  desc 'Extract required XCFrameworks and compress them into zip files'
  task zip: 'build:xcframeworks' do
    Release.frameworks.each { |name| Release.zip_framework(name) }
  end
end

namespace :release do
  desc 'Prepare XCFramework zip files for distribution'
  task prepare: 'package:zip' do
    Release.print_artifact_summary!
  end
end

task default: 'release:prepare'
