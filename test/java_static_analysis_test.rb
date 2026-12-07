# frozen_string_literal: true

require_relative 'tmp_env'
require 'minitest/autorun'
require 'open3'
require 'tmpdir'
require 'fileutils'
require 'json'

# Acceptance tests for java/bin/java-static-analysis and java-install-tools. The
# analyzers are stub executables that record their arguments, so nothing is
# downloaded or installed and no JDK is needed.
class JavaStaticAnalysisTest < Minitest::Test
  ROOT = File.expand_path('..', __dir__)
  ANALYSIS = File.join(ROOT, 'java', 'bin', 'java-static-analysis')
  INSTALLER = File.join(ROOT, 'java', 'bin', 'java-install-tools')
  TEMPLATES = File.join(ROOT, 'java', 'templates')
  TOOLS = %w[checkstyle pmd osv-scanner spotbugs google-java-format].freeze

  def setup
    @tmp = Dir.mktmpdir('java-static-test')
    @repo = File.join(@tmp, 'repo')
    @bin = File.join(@tmp, 'bin')
    @trace = File.join(@tmp, 'trace.jsonl')
    FileUtils.mkdir_p([@repo, @bin])
    TOOLS.each { |tool| stub(tool, @bin) }
    write('src/main/java/demo/A.java', "package demo;\nclass A {}\n")
    write('gradle.lockfile', "# locked\n")
  end

  def teardown
    FileUtils.remove_entry(@tmp) if @tmp
  end

  def stub(name, dir)
    path = File.join(dir, name)
    File.write(path, <<~RUBY)
      #!#{RbConfig.ruby}
      require 'json'
      File.open(ENV.fetch('TRACE'), 'a') { |f| f.puts([File.basename($PROGRAM_NAME), *ARGV].to_json) }
      exit(ENV['FAIL'] == File.basename($PROGRAM_NAME) ? 4 : 0)
    RUBY
    File.chmod(0o755, path)
  end

  def write(relative, text)
    path = File.join(@repo, relative)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, text)
    path
  end

  def env(extra = {})
    { 'PATH' => @bin, 'TRACE' => @trace, 'JAVA_STANDARDS_HOME' => File.join(@tmp, 'no-home') }.merge(extra)
  end

  def analyze(*, extra: {})
    Open3.capture3(env(extra), RbConfig.ruby, ANALYSIS, *, chdir: @repo)
  end

  def trace
    File.exist?(@trace) ? File.readlines(@trace).map { |line| JSON.parse(line) } : []
  end

  def real(path)
    File.realpath(path)
  end

  # --- java-static-analysis ------------------------------------------------------

  def test_default_checks_use_templates_and_source_roots
    out, err, status = analyze
    assert status.success?, err
    assert_match(/Static review passed/, out)
    calls = trace
    assert_equal %w[checkstyle pmd osv-scanner], calls.map(&:first)
    src = File.join(real(@repo), 'src')
    assert_equal ['checkstyle', '-c', File.join(TEMPLATES, 'checkstyle.xml'), src], calls[0]
    assert_equal ['pmd', 'check', '--no-progress', '--no-cache', '-f', 'text', '-R',
                  File.join(TEMPLATES, 'pmd-ruleset.xml'), '-d', src], calls[1]
    assert_equal ['osv-scanner', 'scan', 'source', '-r', real(@repo)], calls[2]
  end

  def test_project_configuration_takes_precedence
    checkstyle = write('config/checkstyle/checkstyle.xml', "<module name=\"Checker\"/>\n")
    pmd = write('config/pmd.xml', "<ruleset/>\n")
    _, err, status = analyze('--checkstyle', '--pmd')
    assert status.success?, err
    assert_equal real(checkstyle), trace[0][2]
    assert_equal real(pmd), trace[1][7]
  end

  def test_multi_module_source_roots_skip_build_output
    write('core/src/main/java/demo/B.java', "package demo;\nclass B {}\n")
    write('core/build/generated/src/C.java', "class C {}\n")
    _, err, status = analyze('--checkstyle')
    assert status.success?, err
    roots = trace[0][3..]
    assert_equal [File.join(real(@repo), 'core/src'), File.join(real(@repo), 'src')], roots
  end

  def test_explicit_check_runs_only_selected_analyzer_and_checks_failure
    _, err, status = analyze('--pmd', extra: { 'FAIL' => 'pmd' })
    refute status.success?
    assert_match(/pmd failed \(4\)/, err)
    assert_equal ['pmd'], trace.map(&:first)
  end

  def test_missing_analyzer_is_a_failure
    FileUtils.rm_f(File.join(@bin, 'osv-scanner'))
    _, err, status = analyze
    refute status.success?
    assert_match(/required analyzer missing: osv-scanner/, err)
  end

  def test_tools_home_is_searched
    home = File.join(@tmp, 'home')
    FileUtils.mkdir_p(File.join(home, 'bin'))
    FileUtils.mv(File.join(@bin, 'pmd'), File.join(home, 'bin', 'pmd'))
    _, err, status = analyze('--pmd', extra: { 'JAVA_STANDARDS_HOME' => home })
    assert status.success?, err
    assert_equal ['pmd'], trace.map(&:first)
  end

  def test_osv_requires_a_lockfile
    FileUtils.rm_f(File.join(@repo, 'gradle.lockfile'))
    _, err, status = analyze('--osv')
    refute status.success?
    assert_match(/dependency lockfile/, err)
    assert_empty trace
  end

  def test_spotbugs_needs_compiled_classes
    _, err, status = analyze('--spotbugs')
    refute status.success?
    assert_match(/compiled classes/, err)
    classes = File.join(@repo, 'build/classes/java/main')
    FileUtils.mkdir_p(classes)
    _, err, status = analyze('--spotbugs')
    assert status.success?, err
    assert_equal ['spotbugs', '-textui', '-exitcode', '-effort:max', '-medium', File.join(real(@repo), 'build/classes/java/main')],
                 trace.last
    _, err, status = analyze('--spotbugs', '--classes', 'elsewhere')
    assert status.success?, err
    assert_equal File.join(real(@repo), 'elsewhere'), trace.last.last
  end

  def test_format_check_receives_sources_but_not_build_output
    write('build/generated/D.java', "class D {}\n")
    _, err, status = analyze('--format')
    assert status.success?, err
    call = trace.last
    assert_equal ['google-java-format', '--dry-run', '--set-exit-if-changed'], call[0, 3]
    assert_equal [File.join(real(@repo), 'src/main/java/demo/A.java')], call[3..]
  end

  def test_unknown_option_is_rejected
    _, err, status = analyze('--geiger')
    refute status.success?
    assert_match(/invalid option/, err)
  end

  # --- java-install-tools ----------------------------------------------------------

  def install(*, home: File.join(@tmp, 'user'))
    Open3.capture3({ 'HOME' => home, 'JAVA_STANDARDS_HOME' => nil }, RbConfig.ruby, INSTALLER, *)
  end

  def test_installer_lists_and_dry_runs_without_writing
    prefix = File.join(@tmp, 'prefix')
    out, err, status = install('--prefix', prefix, '--list')
    assert status.success?, err
    TOOLS.each { |tool| assert_includes out, tool }
    out, err, status = install('--prefix', prefix, '--dry-run')
    assert status.success?, err
    assert_match(/would install pmd 7\.30\.0/, out)
    refute File.exist?(prefix)
  end

  def test_installer_check_only_reports_missing_and_present_tools
    prefix = File.join(@tmp, 'prefix')
    out, _, status = install('--prefix', prefix, '--check-only', 'pmd')
    refute status.success?
    assert_match(/pmd 7\.30\.0 missing/, out)
    FileUtils.mkdir_p([File.join(prefix, 'opt', 'pmd-7.30.0'), File.join(prefix, 'bin')])
    stub('pmd', File.join(prefix, 'bin'))
    out, err, status = install('--prefix', prefix, '--check-only', 'pmd')
    assert status.success?, err
    assert_match(/all selected tools present/, out)
  end

  def test_installer_refuses_shared_bin_directories_and_unknown_tools
    home = File.join(@tmp, 'user')
    _, err, status = install('--prefix', File.join(home, '.local'), '--dry-run', home: home)
    refute status.success?
    assert_match(/refusing to install launchers/, err)
    _, err, status = install('--prefix', File.join(@tmp, 'prefix'), '--dry-run', 'nope')
    refute status.success?
    assert_match(/unknown tool\(s\): nope/, err)
  end
end
