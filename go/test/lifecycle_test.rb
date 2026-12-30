# frozen_string_literal: true

require 'etc'
require_relative 'fixture'

class LifecycleTest < ToolFixture
  def test_literal_commit_messages_and_local_snapshot
    message = 'fix: "quotes" $(touch injected) `touch injected` ; $HOME'
    write('change.txt', 'hello')
    succeeds('commit', message)
    assert_equal message, command('log', '-1', '--format=%s').strip
    refute File.exist?(File.join(@repo, 'injected'))
    assert_equal 'fast', JSON.parse(File.read(record_path)).fetch('level')
    write('change.txt', 'snapshot')
    reset_trace
    succeeds('snapshot')
    refute(trace.any? { |row| row.first == 'go' || row[1] == 'push' })
  end

  def test_absent_gate_nonzero_gate_staging_and_commit_failures
    write('change.txt', 'hello')
    FileUtils.rm(File.join(@repo, 'tools/gate'))
    assert_match(/required entry point missing/, fails('commit', 'fix: test'))
    refute File.exist?(record_path)
    copy_templates
    assert_match(/failed/, fails('commit', 'fix: test', env: { 'FAIL_TOOL' => 'go' }))
    %w[add commit].each do |operation|
      assert_match(/git #{operation} failed/, fails('commit', 'fix: test', env: { 'FAIL_GIT' => operation }))
      refute File.exist?(record_path)
    end
  end

  def test_missing_upstream_invalid_version_and_dirty_state_are_preflight_failures
    assert_match(/failed/, fails('bump'))
    assert_equal "1.2.3\n", File.read(File.join(@repo, 'VERSION'))
    add_remote
    write('VERSION', "1.2\n")
    assert_match(/invalid semantic version/, fails('bump'))
    write('VERSION', "1.2.3\n")
    write('change.txt', 'dirty')
    assert_match(/clean working tree/, fails('bump'))
    assert_equal "1.2.3\n", File.read(File.join(@repo, 'VERSION'))
  end

  def test_fast_and_legacy_verification_cannot_skip_full_release
    add_remote
    write('change.txt', 'hello')
    succeeds('commit', 'fix: change')
    reset_trace
    succeeds('bump')
    assert(trace.any? { |row| row.include?('-race') })
    File.write(record_path, command('rev-parse', 'HEAD'))
    reset_trace
    succeeds('bump')
    assert(trace.any? { |row| row.include?('-race') })
    assert_equal "1.2.5\n", File.read(File.join(@repo, 'VERSION'))
  end

  def test_metadata_full_verification_reuses_checks_and_rebuilds
    setting('VERSION_KIND', ':metadata')
    add_remote
    succeeds('commit', '--full', 'chore: metadata')
    reset_trace
    succeeds('bump')
    refute(trace.any? { |row| row.include?('-race') || row[1] == 'test' })
    assert(trace.any? { |row| row[1] == 'build' })
    assert_equal 'built 1.2.4', File.read(File.join(@repo, 'bin/app'))
    assert_equal command('rev-parse', 'HEAD').strip, command('ls-remote', 'origin', 'refs/heads/main').split.first
    refute File.exist?(record_path)
  end

  def test_changed_source_settings_baselines_and_embed_invalidate_reuse
    setting('VERSION_KIND', ':metadata')
    add_remote
    succeeds('commit', '--full', 'chore: settings')
    write('main.go', "package main\n\nfunc main() { println(1) }\n")
    checkpoint
    reset_trace
    succeeds('bump')
    assert(trace.any? { |row| row.include?('-race') })
    write('tools/staticcheck-baseline.txt', '')
    succeeds('commit', '--full', 'chore: baseline')
    reset_trace
    succeeds('bump', env: { 'EMBED_FILES' => 'VERSION' })
    assert(trace.any? { |row| row.include?('-race') })
  end

  def test_bump_moves_the_toolchain_to_the_current_patch
    add_remote
    succeeds('bump')
    gets = trace.select { |row| row[0..1] == %w[go get] }.map { |row| row[2] }
    assert_equal ['toolchain@go1.26.0', 'toolchain@patch'], gets
    first_get = trace.index { |row| row[1] == 'get' }
    assert_operator(first_get, :<, trace.index { |row| row.include?('-race') })
    setting('UPDATE_TOOLCHAIN', 'false')
    checkpoint
    succeeds('bump')
    refute(trace.any? { |row| row[1] == 'get' })
    assert_equal "1.2.5\n", File.read(File.join(@repo, 'VERSION'))
  end

  def test_rejected_push_resumes_without_another_bump
    bare = add_remote
    hook = File.join(bare, 'hooks/pre-receive')
    File.write(hook, "#!#{RbConfig.ruby}\nexit 1\n")
    File.chmod(0o755, hook)
    err = fails('bump')
    assert_match(/Local state retained/, err)
    assert_equal "1.2.4\n", File.read(File.join(@repo, 'VERSION'))
    assert_match(/unfinished release/, fails('bump'))
    FileUtils.rm(hook)
    succeeds('bump', '--resume')
    assert_equal "1.2.4\n", File.read(File.join(@repo, 'VERSION'))
    refute File.exist?(record_path('release'))
  end

  def test_remote_mismatch_and_query_failures_preserve_resume_state
    add_remote
    assert_match(/remote verification mismatch/, fails('bump', env: { 'REMOTE_MISMATCH' => '1' }))
    assert File.exist?(record_path('release'))
    assert_match(/ls-remote failed/, fails('bump', '--resume', env: { 'FAIL_GIT' => 'ls-remote' }))
    succeeds('bump', '--resume')
    assert_equal "1.2.4\n", File.read(File.join(@repo, 'VERSION'))
  end

  def test_install_declared_targets_and_failure
    assert_match(/unsupported/, fails('install'))
    target = File.join(@tmp, 'installed/app')
    setting('INSTALL_TARGETS', "{ 'bin/app' => #{target.inspect} }.freeze")
    succeeds('install')
    assert_equal File.binread(File.join(@repo, 'bin/app')), File.binread(target)
    assert File.executable?(target)
    reset_trace
    refute(trace.any? { |row| row.first == 'git' })
    setting('INSTALL_TARGETS', "{ 'bin/app' => #{@tmp.inspect} }.freeze")
    assert_match(/mismatch|directory/, fails('install'))
  end

  def test_release_orders_full_gate_push_and_install
    add_remote
    write('change.txt', 'hello')
    succeeds('release', 'fix: release')
    assert_equal(1, trace.count { |row| row.include?('-race') })
    refute(trace.any? { |row| row[1] == 'install' })
    reset_trace
    write('change.txt', 'next')
    setting('INSTALL_TARGETS', "{ 'bin/app' => #{@tmp.inspect} }.freeze")
    err = fails('release', 'fix: next')
    assert_match(/mismatch|directory/, err)
    assert_match(/Release published and verified; installation failed/, err)
    assert_equal command('rev-parse', 'HEAD').strip, command('ls-remote', 'origin', 'refs/heads/main').split.first
  end

  # A release with nothing pending skips tools/commit, whose `git commit`
  # would fail on a clean tree, and still bumps, publishes and installs.
# --no-install publishes as usual and leaves declared targets alone.
def test_release_no_install_publishes_without_installing
  target = File.join(@tmp, 'installed/app')
  setting('INSTALL_TARGETS', "{ 'bin/app' => #{target.inspect} }.freeze")
  add_remote
  write('change.txt', 'hello')
  assert_match(/--no-install: installation skipped/, succeeds('release', '--no-install', 'fix: no install'))
  assert_equal "1.2.4\n", File.read(File.join(@repo, 'VERSION'))
  assert_equal command('rev-parse', 'HEAD').strip, command('ls-remote', 'origin', 'refs/heads/main').split.first
  refute File.exist?(target)
end

def test_release_from_clean_tree_skips_commit
    target = File.join(@tmp, 'installed/app')
    setting('INSTALL_TARGETS', "{ 'bin/app' => #{target.inspect} }.freeze")
    add_remote
    write('change.txt', 'hello')
    checkpoint
    assert_match(/Nothing to commit/, succeeds('release', 'fix: nothing pending'))
    refute_includes command('log', '--format=%s'), 'fix: nothing pending'
    assert_equal "1.2.4\n", File.read(File.join(@repo, 'VERSION'))
    assert_equal 'built 1.2.4', File.read(target)
    assert_equal command('rev-parse', 'HEAD').strip, command('ls-remote', 'origin', 'refs/heads/main').split.first
  end

  # Rerunning a successful release confirms it: no bump, gate, or push, and
  # an installation that already matches the build is left untouched.
  def test_release_twice_confirms_without_bumping_or_reinstalling
    target = File.join(@tmp, 'installed/app')
    setting('INSTALL_TARGETS', "{ 'bin/app' => #{target.inspect} }.freeze")
    add_remote
    write('change.txt', 'hello')
    succeeds('release', 'fix: first')
    released = command('rev-parse', 'HEAD').strip
    inode = File.stat(target).ino
    reset_trace
    out = succeeds('release', 'fix: again')
    assert_match(/Nothing new since release 1\.2\.4/, out)
    assert_match(/already up to date/, out)
    assert_equal released, command('rev-parse', 'HEAD').strip
    assert_equal "1.2.4\n", File.read(File.join(@repo, 'VERSION'))
    refute(trace.any? { |row| row.first == 'git' && row[1] == 'push' })
    refute(trace.any? { |row| row.include?('-race') })
    assert_equal inode, File.stat(target).ino
  end

  # A release commit the upstream branch lacks is an interrupted or diverged
  # release; release must not bump on top of it.
  def test_release_refuses_a_release_commit_the_upstream_lacks
    add_remote
    write('change.txt', 'hello')
    succeeds('release', 'fix: first')
    command('push', '-f', 'origin', 'HEAD~1:refs/heads/main')
    assert_match(%r{1\.2\.4 release commit, but refs/heads/main}, fails('release', 'fix: again'))
    assert_equal "1.2.4\n", File.read(File.join(@repo, 'VERSION'))
  end

  # A changed target is replaced by rename (a running program cannot be
  # overwritten in place), leaving no temporary file behind.
  def test_install_replaces_a_changed_target_by_rename
    target = File.join(@tmp, 'installed/app')
    setting('INSTALL_TARGETS', "{ 'bin/app' => #{target.inspect} }.freeze")
    succeeds('install')
    inode = File.stat(target).ino
    File.write(target, 'stale')
    succeeds('install')
    refute_equal inode, File.stat(target).ino
    assert_equal File.binread(File.join(@repo, 'bin/app')), File.binread(target)
    assert_empty Dir.glob(File.join(File.dirname(target), '.*.tmp'))
  end

  def test_release_stops_on_commit_and_bump_failure
    add_remote
    write('change.txt', 'hello')
    fails('release', 'fix: failure', env: { 'FAIL_GIT' => 'commit' })
    refute(trace.any? { |row| row[1] == 'push' })
    assert_equal "1.2.3\n", File.read(File.join(@repo, 'VERSION'))
    reset_trace
    fails('release', 'fix: failure', env: { 'FAIL_TOOL' => 'govulncheck' })
    refute(trace.any? { |row| row[1] == 'push' })
  end

  # `tools/release --help` once committed pending work as "--help", bumped the
  # version and pushed. Help must print and run nothing, wherever the flag sits;
  # a message that looks like an option must be refused before anything runs.
  def test_install_uses_install_bin_when_present
    bin_dir = File.join(@tmp, 'arch_bin')
    FileUtils.mkdir_p(bin_dir)
    File.write(File.join(bin_dir, '_arch_exec'), "#!/usr/bin/env ruby\n")
    File.chmod(0o555, File.join(bin_dir, '_arch_exec'))
    platform = "#{Etc.uname[:sysname].downcase}-#{Etc.uname[:machine]}"
    install_bin = File.join(bin_dir, 'install_bin')
    File.write(install_bin, <<~RUBY)
      #!#{RbConfig.ruby}
      require 'fileutils'
      require 'optparse'
      opts = {}
      parser = OptionParser.new do |o|
        o.on('--dir D') { |v| opts[:dir] = v }
        o.on('--name N') { |v| opts[:name] = v }
      end
      parser.parse!
      arch = File.join(opts[:dir], 'arch', #{platform.inspect})
      FileUtils.mkdir_p(arch)
      dest = File.join(arch, opts[:name])
      FileUtils.cp(ARGV.fetch(0), dest)
      File.chmod(0o755, dest)
      link = File.join(opts[:dir], opts[:name])
      FileUtils.rm_f(link)
      File.symlink('_arch_exec', link)
    RUBY
    File.chmod(0o755, install_bin)
    target = File.join(bin_dir, 'app')
    setting('INSTALL_TARGETS', "{ 'bin/app' => #{target.inspect} }.freeze")
    succeeds('install')
    arch_file = File.join(bin_dir, 'arch', platform, 'app')
    assert_equal File.binread(File.join(@repo, 'bin/app')), File.binread(arch_file)
    assert_equal '_arch_exec', File.readlink(target)
    assert_match(/already up to date/, succeeds('install'))
  end

  def test_install_script_via_install_bin_tolerates_normalized_mode
    bin_dir = File.join(@tmp, 'arch_bin_script')
    FileUtils.mkdir_p(bin_dir)
    File.write(File.join(bin_dir, '_arch_exec'), "#!/usr/bin/env ruby\n")
    File.chmod(0o555, File.join(bin_dir, '_arch_exec'))
    install_bin = File.join(bin_dir, 'install_bin')
    File.write(install_bin, <<~RUBY)
      #!#{RbConfig.ruby}
      require 'fileutils'
      require 'optparse'
      opts = {}
      parser = OptionParser.new do |o|
        o.on('--dir D') { |v| opts[:dir] = v }
        o.on('--name N') { |v| opts[:name] = v }
      end
      parser.parse!
      dest = File.join(opts[:dir], opts[:name])
      FileUtils.cp(ARGV.fetch(0), dest)
      File.chmod(0o755, dest)
    RUBY
    File.chmod(0o755, install_bin)
    orig_build = File.join(@repo, 'tools/build_orig')
    build_script = File.join(@repo, 'tools/build')
    File.rename(build_script, orig_build)
    File.write(build_script, <<~RUBY)
      #!#{RbConfig.ruby}
      exit 1 unless system([#{orig_build.inspect}, #{orig_build.inspect}])
      File.chmod(0o775, #{File.join(@repo, 'bin/app').inspect})
    RUBY
    File.chmod(0o755, build_script)
    target = File.join(bin_dir, 'app')
    setting('INSTALL_TARGETS', "{ 'bin/app' => #{target.inspect} }.freeze")
    succeeds('install')
    refute File.symlink?(target)
    assert File.executable?(target)
    assert_equal 0o755, File.stat(target).mode & 0o777
    assert_match(/already up to date/, succeeds('install'))
  end

  def test_help_runs_nothing_and_option_like_messages_are_refused
    write('change.txt', 'pending')
    state = [command('rev-parse', 'HEAD'), command('status', '--porcelain')]
    reset_trace
    %w[release commit snapshot bump gate install lint build check].each do |name|
      %w[--help -h].each { |flag| assert_match(%r{\AUsage: tools/}, succeeds(name, flag)) }
    end
    assert_match(%r{\AUsage: tools/release}, succeeds('release', '--install', 'fix: real', '-h'))
    assert_empty trace, 'help ran a tool'
    %w[release commit snapshot].each do |name|
      assert_match(/looks like an option: --bogus/, fails(name, '--bogus'))
    end
    assert_match(/commit message is empty/, fails('commit', '  '))
    refute(trace.any? { |row| %w[add commit push].include?(row[1]) }, 'a refused message reached git')
    assert_equal state, [command('rev-parse', 'HEAD'), command('status', '--porcelain')]
  end
end
