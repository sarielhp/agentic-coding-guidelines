# frozen_string_literal: true

require 'etc'
require_relative 'tmp_env'
require_relative 'tooling_fixture'

module LifecycleContract
  def test_commit_is_local_and_message_is_literal
    write('change.txt', 'hello')
    message = 'fix: "quotes" $(touch injected) `touch injected` ; $HOME'
    succeeds('commit', message)
    assert_equal message, git('log', '-1', '--format=%s').strip
    refute File.exist?(File.join(@repo, 'injected'))
    refute(trace.any? { |row| row[1] == 'push' })
    assert_equal 'fast', JSON.parse(File.read(marker)).fetch('level')
  end

  def test_missing_gate_and_failed_analyzers_stop_commit
    write('change.txt', 'hello')
    FileUtils.rm(File.join(@repo, 'tools/gate'))
    assert_match(/required entry point missing/, fails('commit', 'fix: test'))
    refute File.exist?(marker)
    copy_templates
    analyzer = auditor
    assert_match(/failed/, fails('commit', 'fix: test', env: { 'FAIL' => analyzer }))
    refute File.exist?(marker)
    setting('TOOLS', "{ #{analyzer.inspect} => '#{@tmp}/missing' }.freeze")
    assert_match(/required tool missing/, fails('gate'))
  end

  def test_staging_commit_and_tag_failures_are_checked
    write('change.txt', 'hello')
    %w[add commit].each do |operation|
      assert_match(/git #{operation} failed/, fails('commit', 'fix: test', env: { 'FAIL' => "git:#{operation}" }))
      refute File.exist?(marker)
    end
    succeeds('commit', 'fix: test')
    add_remote
    assert_match(/git tag failed/, fails('bump', env: { 'FAIL' => 'git:tag' }))
    assert_equal '1.2.4', current_version
    assert File.file?(marker('release'))
    succeeds('bump', '--resume')
    assert_equal '1.2.4', current_version
  end

  def test_upstream_invalid_version_and_dirty_state_fail_before_version_changes
    fails('bump')
    assert_equal '1.2.3', current_version
    add_remote
    write('change.txt', 'dirty')
    assert_match(/clean working tree/, fails('bump'))
    assert_equal '1.2.3', current_version
  end

  def test_full_release_checks_changed_version_and_verifies_only_release_tag
    add_remote
    git('tag', '-a', 'unrelated', '-m', 'not part of release')
    File.write(marker, git('rev-parse', 'HEAD'))
    succeeds('bump')
    assert_equal '1.2.4', current_version
    sha = git('rev-parse', 'HEAD').strip
    assert_equal sha, git('ls-remote', 'origin', 'refs/heads/main').split.first
    assert_equal sha, git('ls-remote', 'origin', 'refs/tags/v1.2.4^{}').split.first
    assert_empty git('ls-remote', 'origin', 'refs/tags/unrelated')
    assert(trace.any? { |row| deep_review_row?(row) })
    refute File.exist?(marker('release'))
  end

  def test_push_rejection_and_remote_mismatch_resume_without_another_bump
    bare = add_remote
    hook = File.join(bare, 'hooks/pre-receive')
    File.write(hook, "#!#{RbConfig.ruby}\nexit 1\n")
    File.chmod(0o755, hook)
    assert_match(/Local state retained/, fails('bump'))
    assert_match(/unfinished release/, fails('bump'))
    assert_equal '1.2.4', current_version
    FileUtils.rm(hook)
    assert_match(/remote branch mismatch/, fails('bump', '--resume', env: { 'REMOTE_MISMATCH' => '1' }))
    succeeds('bump', '--resume')
    assert_equal '1.2.4', current_version
  end

  def test_failed_staging_resume_preserves_pending_version
    add_remote
    assert_match(/git add failed/, fails('bump', env: { 'FAIL' => 'git:add' }))
    assert_equal '1.2.4', current_version
    succeeds('bump', '--resume')
    assert_equal '1.2.4', current_version
  end

  def test_commit_hook_mutation_cannot_record_verification
    write('change.txt', 'hello')
    hook = File.join(@repo, '.git/hooks/pre-commit')
    File.write(hook, "#!#{RbConfig.ruby}\nFile.write('change.txt', 'unchecked')\n")
    File.chmod(0o755, hook)
    assert_match(/commit hook changed/, fails('commit', '--full', 'fix: hook'))
    refute File.exist?(marker)
  end

  def test_install_requires_build_and_declared_targets_and_verifies_contents
    assert_match(/unsupported/, fails('install'))
    target = File.join(@tmp, 'installed/fixture')
    setting('INSTALL_TARGETS', "{ #{artifact.inspect} => #{target.inspect} }.freeze")
    succeeds('install')
    assert_equal File.binread(File.join(@repo, artifact)), File.binread(target)
    assert File.executable?(target)
    assert_match(/undeclared installation names/, fails('install', 'unknown'))
    FileUtils.rm(File.join(@repo, 'tools/build'))
    assert_match(/required entry point missing/, fails('install'))
  end

  def test_install_detects_corruption
    target = File.join(@tmp, 'installed/fixture')
    setting('INSTALL_TARGETS', "{ #{artifact.inspect} => #{target.inspect} }.freeze")
    path = File.join(@repo, 'tools/tooling.rb')
    content = File.read(path)
    assert content.sub!('File.rename(temporary, destination)',
                        "File.rename(temporary, destination)\n    File.binwrite(destination, 'corrupt')")
    File.write(path, content)
    assert_match(/installed artifact mismatch/, fails('install'))
  end

  def test_release_stops_after_each_failed_stage_and_always_installs
    add_remote
    write('change.txt', 'hello')
    fails('release', 'fix: failure', env: { 'FAIL' => 'git:commit' })
    refute(trace.any? { |row| row[1] == 'push' })
    assert_equal '1.2.3', current_version
    reset_trace
    assert_match(/installation skipped/, succeeds('release', 'fix: release'))
    assert_equal '1.2.4', current_version
    target = File.join(@tmp, 'installed/fixture')
    setting('INSTALL_TARGETS', "{ #{artifact.inspect} => #{target.inspect} }.freeze")
    succeeds('release', 'fix: installed')
    assert_equal File.binread(File.join(@repo, artifact)), File.binread(target)
    setting('INSTALL_TARGETS', "{ #{artifact.inspect} => #{@tmp.inspect} }.freeze")
    assert_match(/published and verified; installation failed/, fails('release', '--install', 'fix: next'))
    assert_equal '1.2.6', current_version
  end

  # --no-install publishes as usual and leaves declared targets alone.
  def test_release_no_install_publishes_without_installing
    target = File.join(@tmp, 'installed/fixture')
    setting('INSTALL_TARGETS', "{ #{artifact.inspect} => #{target.inspect} }.freeze")
    add_remote
    write('change.txt', 'hello')
    assert_match(/--no-install: installation skipped/, succeeds('release', '--no-install', 'fix: no install'))
    assert_equal '1.2.4', current_version
    assert_equal git('rev-parse', 'HEAD').strip, git('ls-remote', 'origin', 'refs/heads/main').split.first
    refute File.exist?(target)
  end

  # A release with nothing pending skips tools/commit, whose `git commit`
  # would fail on a clean tree, and still bumps, publishes and installs.
  def test_release_from_clean_tree_skips_commit
    target = File.join(@tmp, 'installed/fixture')
    setting('INSTALL_TARGETS', "{ #{artifact.inspect} => #{target.inspect} }.freeze")
    add_remote
    write('change.txt', 'hello')
    checkpoint
    assert_match(/Nothing to commit/, succeeds('release', 'fix: nothing pending'))
    refute_includes git('log', '--format=%s'), 'fix: nothing pending'
    assert_equal '1.2.4', current_version
    assert_equal File.binread(File.join(@repo, artifact)), File.binread(target)
    assert_equal git('rev-parse', 'HEAD').strip, git('ls-remote', 'origin', 'refs/heads/main').split.first
  end

  # Rerunning a successful release confirms it: no bump or push, and an
  # installation that already matches the build is left untouched.
  def test_release_twice_confirms_without_bumping_or_reinstalling
    target = File.join(@tmp, 'installed/fixture')
    setting('INSTALL_TARGETS', "{ #{artifact.inspect} => #{target.inspect} }.freeze")
    add_remote
    write('change.txt', 'hello')
    succeeds('release', 'fix: first')
    released = git('rev-parse', 'HEAD').strip
    inode = File.stat(target).ino
    reset_trace
    out = succeeds('release', 'fix: again')
    assert_match(/Nothing new since release 1\.2\.4/, out)
    assert_match(/already up to date/, out)
    assert_equal released, git('rev-parse', 'HEAD').strip
    assert_equal '1.2.4', current_version
    refute(trace.any? { |row| row[1] == 'push' })
    assert_equal inode, File.stat(target).ino
  end

  # A release commit the upstream branch lacks is an interrupted or diverged
  # release; release must not bump on top of it.
  def test_release_refuses_a_release_commit_the_upstream_lacks
    add_remote
    write('change.txt', 'hello')
    succeeds('release', 'fix: first')
    git('push', '-f', 'origin', 'HEAD~1:refs/heads/main')
    assert_match(%r{1\.2\.4 release commit, but refs/heads/main}, fails('release', 'fix: again'))
    assert_equal '1.2.4', current_version
  end

  # A changed target is replaced by rename (a running program cannot be
  # overwritten in place), leaving no temporary file behind.
  def test_install_replaces_a_changed_target_by_rename
    target = File.join(@tmp, 'installed/fixture')
    setting('INSTALL_TARGETS', "{ #{artifact.inspect} => #{target.inspect} }.freeze")
    succeeds('install')
    inode = File.stat(target).ino
    File.write(target, 'stale')
    succeeds('install')
    refute_equal inode, File.stat(target).ino
    assert_equal File.binread(File.join(@repo, artifact)), File.binread(target)
    assert_empty Dir.glob(File.join(File.dirname(target), '.*.tmp'))
  end

  def test_snapshot_has_no_gate_or_push
    write('change.txt', 'checkpoint')
    succeeds('snapshot', 'chore: checkpoint')
    refute(trace.any? { |row| row.first != 'git' || row[1] == 'push' })
  end

  def test_gate_check_and_make_delegates_do_not_duplicate_work
    succeeds('gate')
    expected = trace.count { |row| row.first == auditor }
    reset_trace
    succeeds('check')
    assert_equal(expected, trace.count { |row| row.first == auditor })
    write('Makefile', File.read(File.join(ToolingFixture::ROOT, self.class::LANGUAGE, 'templates/Makefile.snippet')))
    reset_trace
    out, err, status = Open3.capture3(@env, 'make', 'check', chdir: @repo)
    assert status.success?, "#{out}#{err}"
    assert_equal(1, trace.count { |row| row.first == auditor })
  end

  # Temporary files go under <tmpdir>/<user>/<project>/: the gate rejects a
  # direct temporary directory in a tool unless the line is marked, and tests
  # run with TMPDIR and XDG_CACHE_HOME inside the tree.
  def test_temporary_files_stay_in_the_project_tree
    write('tools/scratch', "#!/usr/bin/env ruby\n# frozen_string_literal: true\n\nDir.mktmpdir(\"x\") { nil }\n")
    assert_match(%r{temporary files outside .*tools/scratch:4: Dir\.mktmpdir}m, fails('gate'))
    write('tools/scratch', "#!/usr/bin/env ruby\n# frozen_string_literal: true\n\nDir.mktmpdir(\"x\") { nil } # tmp-exempt: fixture\n")
    succeeds('gate')
    trace_file = File.join(@tmp, 'tmpdir-trace')
    if self.class::LANGUAGE == 'ruby'
      write('test/tmpdir_test.rb', <<~'TEST')
        require 'minitest/autorun'
        class TmpdirTest < Minitest::Test
          def test_tmpdir
            File.write(ENV.fetch('TMPDIR_TRACE'), "#{ENV['TMPDIR']}\n#{ENV['XDG_CACHE_HOME']}")
            assert true
          end
        end
      TEST
    end
    succeeds('test', env: { 'TMPDIR_TRACE' => trace_file })
    tmpdir, cache = File.read(trace_file).lines(chomp: true)
    run_dir = File.dirname(tmpdir)
    assert run_dir.start_with?(File.join(Dir.tmpdir, ProjectTmp.user_name, 'app with spaces', 'test-run', '')), run_dir
    assert_equal [File.join(run_dir, 'tmp'), File.join(run_dir, 'cache')], [tmpdir, cache]
    refute File.exist?(run_dir), 'the test run directory is removed afterwards'
  end

  def test_ignored_inputs_invalidate_resume_verification
    setting('VERIFICATION_INPUTS', "['private-input'].freeze")
    write('.gitignore', "/target/\n/private-input\n")
    write('private-input', 'before')
    checkpoint
    add_remote
    fails('bump', env: { 'FAIL' => 'git:push' })
    write('private-input', 'after')
    assert_match(/checked inputs changed/, fails('bump', '--resume'))
  end

  def reject_pushes(bare)
    hook = File.join(bare, 'hooks/pre-receive')
    File.write(hook, "#!#{RbConfig.ruby}\nexit 1\n")
    File.chmod(0o755, hook)
    hook
  end

  def test_abandon_drops_unpublished_release_commit_and_tag
    hook = reject_pushes(add_remote)
    start = git('rev-parse', 'HEAD')
    assert_match(/--abandon drops it/, fails('bump'))
    assert_match(/Abandoned release 1\.2\.4/, succeeds('bump', '--abandon'))
    assert_equal [start, '1.2.3', ''], [git('rev-parse', 'HEAD'), current_version, git('status', '--porcelain')]
    assert_empty git('tag', '--list', 'v1.2.4')
    refute File.exist?(marker('release'))
    FileUtils.rm(hook)
    succeeds('bump')
    assert_equal '1.2.4', current_version
  end

  # The case that motivated --abandon: a fix committed while the bump was
  # pending leaves --resume nothing it may do.
  def test_abandon_restores_uncommitted_version_after_head_moved
    add_remote
    fails('bump', env: { 'FAIL' => 'git:add' })
    write('fix.txt', 'fix')
    git('add', 'fix.txt')
    git('commit', '-m', 'fix')
    assert_match(/--abandon/, fails('bump', '--resume'))
    succeeds('bump', '--abandon')
    assert_equal '1.2.3', current_version
    refute File.exist?(marker('release'))
    assert_match(/no interrupted release to abandon/, fails('bump', '--abandon'))
  end

  def test_abandon_refuses_a_release_that_reached_the_remote
    hook = reject_pushes(add_remote)
    fails('bump')
    FileUtils.rm(hook)
    git('push', 'origin', 'HEAD:refs/heads/main')
    assert_match(/already reached the remote/, fails('bump', '--abandon'))
    assert File.file?(marker('release'))
    succeeds('bump', '--resume')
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
    target = File.join(bin_dir, File.basename(artifact))
    setting('INSTALL_TARGETS', "{ #{artifact.inspect} => #{target.inspect} }.freeze")
    succeeds('install')
    arch_file = File.join(bin_dir, 'arch', platform, File.basename(target))
    assert_equal File.binread(File.join(@repo, artifact)), File.binread(arch_file)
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
      File.chmod(0o775, #{File.join(@repo, artifact).inspect})
    RUBY
    File.chmod(0o755, build_script)
    target = File.join(bin_dir, File.basename(artifact))
    setting('INSTALL_TARGETS', "{ #{artifact.inspect} => #{target.inspect} }.freeze")
    succeeds('install')
    refute File.symlink?(target)
    assert File.executable?(target)
    assert_equal 0o755, File.stat(target).mode & 0o777
    assert_match(/already up to date/, succeeds('install'))
  end

  def test_help_runs_nothing_and_option_like_messages_are_refused
    write('change.txt', 'pending')
    state = [git('rev-parse', 'HEAD'), git('status', '--porcelain')]
    reset_trace
    %w[release commit snapshot bump gate install lint test build check].each do |name|
      %w[--help -h].each { |flag| assert_match(%r{\AUsage: tools/}, succeeds(name, flag)) }
    end
    assert_match(%r{\AUsage: tools/release}, succeeds('release', '--install', 'fix: real', '-h'))
    assert_match(%r{\AUsage: tools/install}, succeeds('install', '--link', '--help'))
    assert_empty trace, 'help ran a tool'
    %w[release commit snapshot].each do |name|
      assert_match(/looks like an option: --bogus/, fails(name, '--bogus'))
    end
    assert_match(/commit message is empty/, fails('commit', '  '))
    refute(trace.any? { |row| %w[add commit push].include?(row[1]) }, 'a refused message reached git')
    assert_equal state, [git('rev-parse', 'HEAD'), git('status', '--porcelain')]
  end
end

class RustLifecycleTest < ToolingFixture
  LANGUAGE = 'rust'
  include LifecycleContract
end

class RubyLifecycleTest < ToolingFixture
  LANGUAGE = 'ruby'
  include LifecycleContract
end

class JuliaLifecycleTest < ToolingFixture
  LANGUAGE = 'julia'
  include LifecycleContract
end
