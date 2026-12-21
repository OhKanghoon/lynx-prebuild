# frozen_string_literal: true

require 'cocoapods'
require 'digest'
require 'fileutils'
require 'json'
require 'open-uri'
require 'open3'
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

  # Every XCFramework in the directory is released: the ones the build compiles,
  # so adding a source pod to the Podfile is enough to add it to the release, and
  # the official ones OfficialFrameworks.redistribute! adds afterwards. This glob is
  # deliberately not the thing that decides completeness -- build_xcframeworks.sh
  # asserts its output against the pods CocoaPods compiles and fails the build on
  # any mismatch, and redistribute! raises on any framework it cannot produce.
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

  # Debug info is almost all of an archive's size: the official Lynx simulator
  # slice is 3.9 GB with it and 83 MB without. Tools that read a whole file to
  # hash it, such as Tuist, fail on archives past 2 GB. Symbol names live in the
  # symbol table, not in debug info, so crash reports still resolve to functions.
  #
  # strip skips object files without a symbol table, so a few official ones keep
  # their debug info: empty translation units with no code that nothing can
  # reference. Every object file with symbols must have none left.
  def assert_no_debug_info!(name)
    binaries = Dir.glob(File.join(ensure_framework!(name), '*', "#{name}.framework", name))
    raise "No binaries found in #{name}.xcframework" if binaries.empty?

    binaries.each do |binary|
      load_commands, status = Open3.capture2('otool', '-l', binary)
      raise "otool failed on #{binary}" unless status.success?

      object_files = load_commands.split(/^(?=#{Regexp.escape(binary)}\()/).drop(1)
      raise "No object files listed for #{binary}" if object_files.empty?

      with_debug_info = object_files.select do |object_file|
        symbol_count = object_file[/cmd LC_SYMTAB\n(?:.*\n)*?\s*nsyms (\d+)/, 1].to_i
        symbol_count.positive? && object_file.include?('segname __DWARF')
      end
      next if with_debug_info.empty?

      object_names = with_debug_info.map { |object_file| object_file.lines.first[/\((.+?)\)/, 1] }
      raise "Debug info left in #{binary}: #{object_names.first(5).join(', ')}"
    end
  end

  def zip_framework(name)
    ensure_dirs!
    assert_no_debug_info!(name)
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
# downloaded so the pods built in this repo compile against the exact headers of
# the binaries they will be linked with, and re-released without debug info.
module OfficialFrameworks
  extend self

  ROOT = File.join(Release::ROOT, 'official')
  FRAMEWORKS_DIR = File.join(ROOT, 'frameworks')
  DOWNLOAD_DIR = File.join(ROOT, 'downloads')

  # Every official framework the app links next to the ones built here.
  REDISTRIBUTED = %w[BaseDevtool DebugRouter Lynx LynxBase LynxDevtool LynxServiceAPI PrimJS].freeze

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
    FileUtils.mkdir_p(FRAMEWORKS_DIR)
    published = artifacts
    names.each do |name|
      zip = download!(name, published)
      FileUtils.rm_rf(File.join(FRAMEWORKS_DIR, "#{name}.xcframework"))
      Release.run!('ditto', '-x', '-k', zip, FRAMEWORKS_DIR)
    end
  end

  # Strips debug info in place, keeping the symbol table. Run after
  # build_xcframeworks.sh, which starts by clearing the output directory.
  def redistribute!
    published = artifacts
    REDISTRIBUTED.each do |name|
      zip = download!(name, published)
      destination = File.join(Release::XCFRAMEWORK_DIR, "#{name}.xcframework")
      FileUtils.rm_rf(destination)
      Release.run!('ditto', '-x', '-k', zip, Release::XCFRAMEWORK_DIR)
      binaries = Dir.glob(File.join(destination, '*', "#{name}.framework", name))
      raise "No binaries found in #{destination}" if binaries.empty?

      # strip warns once for every object file without a symbol table, thousands
      # of lines for Lynx. Its exit status still reports failures, and
      # Release.assert_no_debug_info! checks the result before zipping.
      binaries.each do |binary|
        puts "→ xcrun strip -S #{binary.shellescape}"
        raise "Command failed: xcrun strip -S #{binary.shellescape}" unless system('xcrun', 'strip', '-S', binary, err: File::NULL)
      end
    end
  end

  def download!(name, published)
    FileUtils.mkdir_p(DOWNLOAD_DIR)
    artifact = published.fetch(name) { raise "#{name} is not published in lynx-spm #{version}" }
    zip = File.join(DOWNLOAD_DIR, artifact.fetch('file'))
    Release.run!('curl', '--fail', '--location', '--silent', '--show-error', '--output', zip, artifact.fetch('url')) unless File.exist?(zip)
    actual = Digest::SHA256.file(zip).hexdigest
    raise "Checksum mismatch for #{zip}: expected #{artifact.fetch('checksum')}, got #{actual}" unless actual == artifact.fetch('checksum')

    zip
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

  desc 'Add the official XCFrameworks the app links, stripped of debug info'
  task redistributed: :xcframeworks do
    OfficialFrameworks.redistribute!
  end
end

namespace :package do
  desc 'Extract required XCFrameworks and compress them into zip files'
  task zip: 'build:redistributed' do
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
