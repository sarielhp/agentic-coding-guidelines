# frozen_string_literal: true

require 'open3'

# Shared helpers for the Java tooling wrappers: locating executables, running
# them without a shell, and discovering Java sources.
module AnalysisSupport
  module_function

  IGNORED_DIRECTORIES = %w[.git build .gradle out target bin node_modules .idea vendor junk .bws].freeze
  TEST_FILE = /(?:Test|Tests|IT)\.java\z/

  def executable(name)
    if name.include?(File::SEPARATOR)
      path = File.expand_path(name)
      raise "required analyzer missing: #{name}" unless File.file?(path) && File.executable?(path)

      return path
    end
    path = ENV.fetch('PATH', '').split(File::PATH_SEPARATOR).map { |dir| File.join(dir, name) }
              .find { |file| File.file?(file) && File.executable?(file) }
    raise "required analyzer missing: #{name}; bootstrap separately with authorization" unless path

    File.expand_path(path)
  end

  # The java launcher of JAVA_HOME when it is set, otherwise the one on PATH.
  def java_executable
    home = ENV.fetch('JAVA_HOME', '')
    candidate = File.join(home, 'bin', 'java')
    return candidate if !home.empty? && File.file?(candidate) && File.executable?(candidate)

    executable('java')
  end

  def capture(*args)
    Open3.capture3([args.first, args.first], *args.drop(1))
  rescue SystemCallError => e
    raise "cannot execute analyzer: #{e.message}"
  end

  def run(name, *)
    out, err, status = capture(executable(name), *)
    $stdout.write(out)
    $stderr.write(err)
    raise "#{name} failed (#{status.exitstatus || status.termsig})" unless status.success?

    out
  end

  # Prepends a tools directory (made by java-install-tools) to PATH when it exists.
  def add_tools_to_path
    bin = File.join(File.expand_path(ENV.fetch('JAVA_STANDARDS_HOME', '~/.local/share/standards-java')), 'bin')
    return unless File.directory?(bin)

    ENV['PATH'] = ([bin] + ENV.fetch('PATH', '').split(File::PATH_SEPARATOR)).uniq.join(File::PATH_SEPARATOR)
  end

  def ignored?(path)
    path.split('/').intersect?(IGNORED_DIRECTORIES)
  end

  def test_file?(path)
    path.include?('/src/test/') || path.start_with?('src/test/') || path.match?(TEST_FILE)
  end

  # Java sources below the given files and directories, skipping build output,
  # tool directories and files git ignores.
  def java_files(paths)
    found = paths.flat_map { |path| File.directory?(path) ? sources_below(path) : Dir.glob(path) }
    files = found.map { |path| path.delete_prefix('./') }.uniq.sort.select { |path| java_source?(path) }
    reject_git_ignored(files)
  end

  def java_source?(path)
    path.end_with?('.java') && File.file?(path) && !File.symlink?(path)
  end

  # Ignored directories are matched below the given directory only, so a project
  # that itself lives under, say, ~/bin is still scanned.
  def sources_below(directory)
    Dir.glob('**/*.java', base: directory).reject { |relative| ignored?(relative) }
       .map { |relative| File.join(directory, relative) }
  end

  # Drops files that git ignores (scratch directories, generated output). Outside a
  # git repository, or if git is unavailable, every file is kept.
  def reject_git_ignored(files)
    return files if files.empty?

    out, _err, status = Open3.capture3('git', 'check-ignore', '-z', '--stdin', stdin_data: "#{files.join("\0")}\0")
    return files unless status.exitstatus.zero? || status.exitstatus == 1

    ignored = out.split("\0")
    files.reject { |file| ignored.include?(file) }
  rescue SystemCallError
    files
  end
end
