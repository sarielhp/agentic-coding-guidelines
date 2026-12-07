# frozen_string_literal: true

require_relative 'tmp_env'
require 'minitest/autorun'
require 'open3'
require 'tmpdir'
require 'fileutils'

# Acceptance tests for java/bin/java-audit and its Java metrics helper. They need
# a JDK 21 or later (java with the jdk.compiler module) on PATH and are skipped
# otherwise.
class JavaAuditTest < Minitest::Test
  ROOT = File.expand_path('..', __dir__)
  AUDIT = File.join(ROOT, 'java', 'bin', 'java-audit')
  HELPER = File.join(ROOT, 'java', 'bin', 'java-ast-metrics.java')
  TMP_LITERAL = ['', 'tmp', 'scratch'].join('/')

  def self.jdk?
    out, _, status = Open3.capture3('java', '--list-modules')
    status.success? && out.include?('jdk.compiler')
  rescue SystemCallError
    false
  end

  JDK = jdk?

  def setup
    skip 'a JDK (java with jdk.compiler) is not on PATH' unless JDK
    @tmp = Dir.mktmpdir('java-audit-test')
    @src = File.join(@tmp, 'src', 'main', 'java', 'demo')
    FileUtils.mkdir_p(@src)
  end

  def teardown
    FileUtils.remove_entry(@tmp) if @tmp
  end

  def source(name, text, dir: @src)
    FileUtils.mkdir_p(dir)
    path = File.join(dir, name)
    File.write(path, text)
    path
  end

  def klass(name, body, header: '')
    source("#{name}.java", "package demo;\n#{header}\npublic class #{name} {\n#{body}\n}\n")
  end

  def audit(*, env: {})
    Open3.capture3(env, [AUDIT, AUDIT], *, chdir: @tmp)
  end

  def strict(*)
    audit('--strict', *)
  end

  def definition(path, name)
    out, err, status = Open3.capture3('java', HELPER, '--prod', path)
    assert status.success?, err
    row = out.lines.map { |line| line.chomp.split("\t") }.find { |f| f[0] == 'DEF' && f[2] == name }
    refute_nil row, "no definition #{name} in:\n#{out}"
    { lines: row[5].to_i, depth: row[6].to_i, branches: row[7].to_i, params: row[8].to_i, flags: row[9] }
  end

  def plain(text)
    text.gsub(/\e\[[0-9;]*m/, '')
  end

  def ifs(count, indent: '    ')
    (1..count).map { |i| "#{indent}if (x == #{i}) {\n#{indent}  x++;\n#{indent}}" }.join("\n")
  end

  # --- Metric definitions --------------------------------------------------------

  def test_depth_and_branches_follow_the_model
    path = klass('A', <<~JAVA)
      int nested(int x) {
        if (x > 1) {
          for (int i = 0; i < x; i++) {
            if (i > 2) {
              x += i > 5 ? 1 : 2;
            }
          }
        } else if (x < 0) {
          x = 0;
        }
        return x;
      }
    JAVA
    m = definition(path, 'A.nested')
    assert_equal 3, m[:depth]
    # if, for, inner if, ?:, else-if
    assert_equal 5, m[:branches]
  end

  def test_switch_counts_once_and_case_guards_count
    path = klass('B', <<~JAVA)
      int flat(int x) {
        return switch (x) {
          case 1 -> 10;
          case 2 -> 20;
          case 3 -> 30;
          default -> 0;
        };
      }
      String guarded(Object o) {
        return switch (o) {
          case Integer i when i > 3 -> "big";
          case Integer i -> "int";
          default -> "other";
        };
      }
    JAVA
    assert_equal 1, definition(path, 'B.flat')[:branches]
    assert_equal 1, definition(path, 'B.flat')[:depth]
    assert_equal 2, definition(path, 'B.guarded')[:branches]
  end

  def test_lambdas_nest_and_anonymous_classes_are_measured_separately
    path = klass('C', <<~JAVA)
      void wire(java.util.List<Integer> v) {
        v.forEach(x -> {
          if (x > 1) {
            System.err.flush();
          }
        });
        Runnable r = new Runnable() {
          @Override
          public void run() {
            while (true) {
              break;
            }
          }
        };
      }
    JAVA
    wire = definition(path, 'C.wire')
    assert_equal 2, wire[:depth]
    assert_equal 1, wire[:branches]
    run = definition(path, 'C.<anon>.run')
    assert_equal 1, run[:branches]
    assert_equal 'override', run[:flags]
  end

  def test_blank_and_comment_lines_do_not_count
    path = klass('D', <<~JAVA)
      int wide(
          int a,
          int b) {
        // a comment

        /* a block
           comment */
        return a + b;
      }
    JAVA
    m = definition(path, 'D.wide')
    assert_equal 5, m[:lines]
    assert_equal 2, m[:params]
  end

  # --- Policy --------------------------------------------------------------------

  def test_compliant_code_passes
    klass('Ok', "  int ok(int x) {\n    return x + 1;\n  }")
    out, err, status = strict
    assert status.success?, "#{out}#{err}"
    assert_match(/all methods meet/, plain(out))
  end

  def test_depth_above_the_limit_fails_unless_raised
    opening = (1..5).map { |i| "#{'  ' * (i + 1)}if (x > #{i}) {" }.join("\n")
    closing = (1..5).map { |i| "#{'  ' * (6 - i + 1)}}" }.join("\n")
    klass('Deep', "  int deep(int x) {\n#{opening}\n#{'  ' * 7}x++;\n#{closing}\n    return x;\n  }")
    out, _, status = strict
    refute status.success?
    assert_match(/depth 5 \(limit 4\)/, plain(out))
    _, err, relaxed = strict('--max-depth', '5')
    assert relaxed.success?, err
  end

  def test_branches_above_the_limit_fail
    klass('Busy', "  int busy(int x) {\n#{ifs(16)}\n    return x;\n  }")
    out, _, status = strict
    refute status.success?
    assert_match(/16 branches \(limit 15\)/, plain(out))
  end

  def test_non_strict_mode_reports_without_failing
    klass('Busy', "  int busy(int x) {\n#{ifs(16)}\n    return x;\n  }")
    out, err, status = audit
    assert status.success?, err
    assert_match(/\[FAIL\]/, plain(out))
  end

  def test_builders_get_the_longer_tier_but_logic_does_not
    flat = (1..130).map { |i| "    int v#{i} = #{i};" }.join("\n")
    klass('Ui', "  int buildToolbar() {\n#{flat}\n    return v1;\n  }")
    out, err, status = strict
    assert status.success?, "#{out}#{err}"
    klass('Ui', "  int compute() {\n#{flat}\n    return v1;\n  }")
    out, _, status = strict
    refute status.success?
    assert_match(/13\d lines \(limit 110\)/, plain(out))
  end

  def test_dispatchers_and_tests_have_their_tiers
    flat = (1..170).map { |i| "    int v#{i} = #{i};" }.join("\n")
    klass('Ev', "  int handleKey() {\n#{flat}\n    return v1;\n  }")
    _, err, status = strict
    assert status.success?, err
    test_dir = File.join(@tmp, 'src', 'test', 'java', 'demo')
    source('EvTest.java', "package demo;\nclass EvTest {\n  void scenario() {\n#{flat}\n  }\n}\n", dir: test_dir)
    _, err, status = strict
    assert status.success?, err
    out, _, status = strict('--include-tests')
    refute status.success?
    assert_match(/EvTest\.scenario/, plain(out))
  end

  def test_parameter_count_is_limited_except_for_overrides_and_constructors
    many = (1..6).map { |i| "int a#{i}" }.join(', ')
    klass('P', "  P(#{many}) {}\n  int sum(#{many}) {\n    return a1;\n  }")
    out, _, status = strict
    refute status.success?
    assert_match(/P\.sum\(\) \[6 parameters \(limit 5\)\]/, plain(out))
    refute_match(/P\.P\(\)/, plain(out))
  end

  def test_file_length_limits_and_explicit_exemption
    body = (1..30).map { |i| "  static final int C#{i} = #{i};" }.join("\n")
    klass('Big', body)
    out, _, status = strict('--soft', '10', '--max', '20')
    refute status.success?
    assert_match(/\[FAIL\]\s+\d+ lines\s+src.*Big\.java/, plain(out))
    klass('Big', body, header: '// java-audit: allow-long-file')
    _, err, status = strict('--soft', '10', '--max', '20')
    assert status.success?, err
  end

  # --- Idiom and trap rules ------------------------------------------------------

  def test_empty_and_generic_catches_are_traps
    klass('Ex', <<~JAVA)
      void f() {
        try {
          g();
        } catch (Exception e) {
        }
      }
      void g() {}
    JAVA
    out, _, status = strict
    refute status.success?
    assert_match(/\[empty-catch\]/, plain(out))
    assert_match(/\[generic-catch\]/, plain(out))
  end

  def test_commented_catch_and_documented_boundary_pass
    klass('Ex', <<~JAVA)
      void f() {
        try {
          g();
        } catch (IllegalStateException e) {
          // benign: g is idempotent and retried by the caller
        }
        try {
          g();
        } catch (RuntimeException e) { // boundary: task runner isolates plugin failures
          throw new IllegalStateException("plugin failed", e);
        }
      }
      void g() {}
    JAVA
    out, err, status = strict
    assert status.success?, "#{out}#{err}"
  end

  def test_temporary_files_need_a_directory
    klass('T', <<~JAVA)
      java.io.File f() throws java.io.IOException {
        return java.io.File.createTempFile("a", ".b");
      }
      java.nio.file.Path g() throws java.io.IOException {
        return java.nio.file.Files.createTempDirectory("x");
      }
      String h() {
        return "#{TMP_LITERAL}";
      }
      java.nio.file.Path ok(java.nio.file.Path base) throws java.io.IOException {
        return java.nio.file.Files.createTempFile(base, "a", ".b");
      }
      String exempt() {
        return System.getProperty("java.io.tmpdir"); // tmp-exempt: the helper
      }
    JAVA
    out, _, status = strict
    refute status.success?
    assert_equal 3, plain(out).scan('[tmp-file]').size, plain(out)
  end

  def test_test_sources_may_create_temp_files_but_not_name_tmp
    test_dir = File.join(@tmp, 'src', 'test', 'java', 'demo')
    source('TTest.java', <<~JAVA, dir: test_dir)
      package demo;
      class TTest {
        java.nio.file.Path f() throws java.io.IOException {
          return java.nio.file.Files.createTempDirectory("x");
        }
      }
    JAVA
    _, err, status = strict
    assert status.success?, err
    source('UTest.java', "package demo;\nclass UTest {\n  String p = \"#{TMP_LITERAL}\";\n}\n", dir: test_dir)
    out, _, status = strict
    refute status.success?
    assert_match(/UTest\.java:3 \[tmp-file\]/, plain(out))
  end

  def test_else_after_terminal_is_reported
    klass('E', "  int f(int x) {\n    if (x > 0) {\n      return 1;\n    } else {\n      return 2;\n    }\n  }")
    out, _, status = strict
    refute status.success?
    assert_match(/\[else-after-terminal\]/, plain(out))
  end

  def test_optional_fields_and_parameters_are_reported
    header = 'import java.util.Optional;'
    klass('O', "  private Optional<String> name;\n  Optional<String> ok() {\n    return name;\n  }\n  " \
               'void set(Optional<String> v) {}', header: header)
    out, _, status = strict
    refute status.success?
    text = plain(out)
    assert_match(/\[optional-field\].*'name'/, text)
    assert_match(/\[optional-parameter\].*'v'/, text)
    assert_equal 2, text.scan('[optional-').size
  end

  def test_system_out_is_allowed_in_main_and_marked_files_only
    klass('Cli', "  public static void main(String[] a) {\n    System.out.println(1);\n  }")
    _, err, status = strict
    assert status.success?, err
    klass('Lib', "  void f() {\n    System.out.println(1);\n  }")
    out, _, status = strict
    refute status.success?
    assert_match(/Lib\.java:5 \[system-out\]/, plain(out))
    klass('Lib', "  void f() {\n    System.out.println(1);\n  }", header: '// java-audit: allow-stdout')
    _, err, status = strict
    assert status.success?, err
  end

  # --- Failures ------------------------------------------------------------------

  def test_syntax_errors_fail_even_without_strict
    source('Bad.java', "package demo;\nclass Bad {\n  void f( {\n}\n")
    out, _, status = audit
    refute status.success?
    assert_match(/parse error: .*Bad\.java/, plain(out))
  end

  def test_missing_targets_and_missing_java_are_reported
    _, err, status = audit('nonexistent_dir')
    refute status.success?
    assert_match(/no Java sources/, err)
    klass('Ok', "  int ok(int x) {\n    return x;\n  }")
    empty = File.join(@tmp, 'empty-bin')
    FileUtils.mkdir_p(empty)
    env = { 'PATH' => empty, 'JAVA_HOME' => nil }
    _, err, status = Open3.capture3(env, RbConfig.ruby, AUDIT, chdir: @tmp)
    refute status.success?
    assert_match(/required analyzer missing: java/, err)
  end
end
