# frozen_string_literal: true

require_relative 'tmp_env'
require 'fileutils'
require 'minitest/autorun'
require 'open3'
require 'rbconfig'
require 'tmpdir'

# Acceptance tests for latex/tools/git_latex_setup and git_latex_sync, run against
# disposable repositories and a local bare remote standing in for Overleaf.
class LatexGitToolsTest < Minitest::Test
  TOOLS = File.expand_path('../latex/tools', __dir__)
  HELP_FLAGS = %w[-h -H --help -help --H --h].freeze
  # Isolates git from the user's configuration and gives it an identity.
  GIT_ENV = {
    'GIT_CONFIG_GLOBAL' => File::NULL, 'GIT_CONFIG_NOSYSTEM' => '1',
    'GIT_AUTHOR_NAME' => 'Test', 'GIT_AUTHOR_EMAIL' => 'test@example.com',
    'GIT_COMMITTER_NAME' => 'Test', 'GIT_COMMITTER_EMAIL' => 'test@example.com'
  }.freeze

  def run_tool(name, *, dir:)
    Open3.capture3(GIT_ENV, RbConfig.ruby, File.join(TOOLS, name), *, chdir: dir, stdin_data: '')
  end

  def git(dir, *args)
    out, err, status = Open3.capture3(GIT_ENV, 'git', *args, chdir: dir)
    assert status.success?, "git #{args.join(' ')}: #{err}"
    out
  end

  # A bare remote with one commit, and two clones tracking it: "me" and "coauthor".
  def with_remote
    Dir.mktmpdir('latex-git-') do |root|
      git(root, 'init', '-q', '--bare', '-b', 'master', 'remote.git')
      %w[me coauthor].each { |c| git(root, 'clone', '-q', 'remote.git', c) }
      me = File.join(root, 'me')
      File.write(File.join(me, 'paper.tex'), "one\ntwo\nthree\n")
      git(me, 'add', '.')
      git(me, 'commit', '-qm', 'init')
      git(me, 'push', '-q', '-u', 'origin', 'master')
      git(File.join(root, 'coauthor'), 'pull', '-q', 'origin', 'master')
      yield me, File.join(root, 'coauthor')
    end
  end

  def edit_and_push(clone, from, to)
    path = File.join(clone, 'paper.tex')
    File.write(path, File.read(path).sub(from, to))
    git(clone, 'commit', '-qam', "edit #{to}")
    git(clone, 'push', '-q', 'origin', 'HEAD:master')
  end

  def test_help_flags_and_unknown_options
    Dir.mktmpdir('latex-git-') do |dir|
      %w[git_latex_setup git_latex_sync].each do |tool|
        HELP_FLAGS.each do |flag|
          out, _err, status = run_tool(tool, flag, dir: dir)
          assert status.success?, "#{tool} #{flag}"
          assert_match(/\Ausage: #{tool}/, out)
          assert_match(/WORKFLOW/, out)
        end
        _out, err, status = run_tool(tool, '-bogus', dir: dir)
        refute status.success?
        assert_match(/Unknown option: -bogus/, err)
      end
    end
  end

  def test_setup_refuses_without_tex_and_inits_with_tex
    Dir.mktmpdir('latex-git-') do |dir|
      _out, err, status = run_tool('git_latex_setup', dir: dir)
      refute status.success?
      assert_match(/refusing to git init/, err)
      refute File.exist?(File.join(dir, '.git'))

      File.write(File.join(dir, 'paper.tex'), "x\n")
      out, err, status = run_tool('git_latex_setup', dir: dir)
      assert status.success?, err
      assert_match(/init +new git repo/, out)
      assert_match(/no remote/, err)
    end
  end

  def test_setup_is_idempotent_and_keeps_figures_addable
    with_remote do |me, _|
      FileUtils.mkdir_p(File.join(me, 'figs'))
      File.write(File.join(me, '.gitignore'), "*.aux\n*.aux\n")
      File.write(File.join(me, 'paper.bbl'), "bbl\n")
      git(me, 'add', '-f', 'paper.bbl')
      git(me, 'commit', '-qm', 'bbl')

      out, err, status = run_tool('git_latex_setup', dir: me)
      assert status.success?, err
      assert_match(/untrack paper\.bbl/, out)
      ignore = File.read(File.join(me, '.gitignore'))
      assert_equal 1, ignore.lines.count("*.aux\n")
      assert_equal 'true', git(me, 'config', '--local', 'pull.rebase').chomp

      out, _err, status = run_tool('git_latex_setup', dir: me)
      assert status.success?
      assert_equal ignore, File.read(File.join(me, '.gitignore'))
      refute_match(/^  (set|added|untrack|moved) /, out)

      %w[paper.pdf x.bak paper.bbl].each { |f| assert_equal f, git(me, 'check-ignore', f).chomp }
      _o, _e, ignored = Open3.capture3(GIT_ENV, 'git', 'check-ignore', '-q', 'figs/fig.pdf', chdir: me)
      refute ignored.success?, 'PDFs under figs/ must stay addable'
    end
  end

  def test_setup_moves_figure_exception_after_pdf_pattern
    with_remote do |me, _|
      File.write(File.join(me, '.gitignore'), "!**/figs/**/*.pdf\n*.pdf\n")
      _out, err, status = run_tool('git_latex_setup', dir: me)
      assert status.success?, err
      lines = File.read(File.join(me, '.gitignore')).lines.map(&:chomp)
      assert_operator lines.rindex('!**/figs/**/*.pdf'), :>, lines.rindex('*.pdf')
      assert_equal 1, lines.count('!**/figs/**/*.pdf')
    end
  end

  def test_sync_requires_upstream
    Dir.mktmpdir('latex-git-') do |dir|
      git(dir, 'init', '-q')
      _out, err, status = run_tool('git_latex_sync', dir: dir)
      refute status.success?
      assert_match(/No upstream/, err)
    end
  end

  def test_sync_commits_merges_and_pushes
    with_remote do |me, coauthor|
      out, _err, status = run_tool('git_latex_sync', dir: me)
      assert status.success?
      assert_match(/Up to date/, out)

      edit_and_push(coauthor, 'one', 'ONE')
      File.write(File.join(me, 'paper.tex'), File.read(File.join(me, 'paper.tex')).sub('three', 'THREE'))
      File.write(File.join(me, 'intro.tex'), "intro\n")
      File.write(File.join(me, 'notes.zip'), "zip\n")
      out, err, status = run_tool('git_latex_sync', '--no-compile', dir: me)
      assert status.success?, err
      assert_match(/\+ intro\.tex/, out)
      assert_match(/notes\.zip/, out)
      assert_match(/Pushed/, out)
      assert_equal "notes.zip\n", git(me, 'ls-files', '--others', '--exclude-standard')

      git(coauthor, 'pull', '-q', '--no-rebase')
      assert_equal "ONE\ntwo\nTHREE\n", File.read(File.join(coauthor, 'paper.tex'))
    end
  end

  def test_sync_stops_on_conflict_without_terminal
    with_remote do |me, coauthor|
      edit_and_push(coauthor, 'two', 'THEIR two')
      File.write(File.join(me, 'paper.tex'), File.read(File.join(me, 'paper.tex')).sub('two', 'MY two'))
      _out, err, status = run_tool('git_latex_sync', '--no-compile', dir: me)
      refute status.success?
      assert_match(/Conflicts in: paper\.tex/, err)
      git(me, 'fetch', '-q')
      refute_match(/MY two/, git(me, 'show', 'origin/master:paper.tex'), 'nothing may be pushed')

      out, _err, status = run_tool('git_latex_sync', '-info', dir: me)
      assert status.success?
      assert_match(/MERGE IN PROGRESS/, out)
    end
  end

  def test_info_reports_remote_state
    with_remote do |me, coauthor|
      edit_and_push(coauthor, 'one', 'ONE')
      out, _err, status = run_tool('git_latex_sync', '-info', dir: me)
      assert status.success?
      assert_match(/Remote: +origin -> the remote/, out)
      assert_match(/ahead by 1 commit/, out)
      assert_match(/Local: +nothing unpushed/, out)
      assert_equal 'init', git(me, 'log', '-1', '--format=%s').chomp, '-info must not merge'
    end
  end

  # --all syncs every repository below a directory, undoes a conflicted merge, and lists the failures.
  def test_sync_all_runs_every_repository
    with_remote do |me, coauthor|
      root = File.dirname(me)
      edit_and_push(coauthor, 'two', 'THEIR two')
      File.write(File.join(me, 'paper.tex'), File.read(File.join(me, 'paper.tex')).sub('two', 'MY two'))
      lone = File.join(root, 'papers', 'lone')
      FileUtils.mkdir_p(lone)
      git(lone, 'init', '-q')
      state = File.join(me, 'tools', 'state')
      FileUtils.mkdir_p(state)
      git(state, 'init', '-q')
      git(state, 'commit', '-q', '--allow-empty', '-m', 'state')
      out, _err, status = run_tool('git_latex_sync', '--all', root, '--no-compile', dir: root)
      refute status.success?
      assert_match(%r{\[1/3\] .*coauthor}, out)
      assert_match(/1 of 3 repositories done/, out)
      refute_match(%r{^\[\d/\d\] .*tools/state}, out, 'a tool state repository is skipped')
      assert_match(/FAILED \(2\):\n.*me: Merge undone.*\n.*lone: No upstream/, out)
      assert_empty git(me, 'diff', '--name-only', '--diff-filter=U'), 'the conflicted merge is undone'
      out, = run_tool('git_latex_sync', '-info', dir: me)
      refute_match(/MERGE IN PROGRESS/, out)
      assert_match(/MY two/, File.read(File.join(me, 'paper.tex')))
    end
  end

  def write_files(root, files)
    files.each do |rel, content|
      path = File.join(root, rel)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, content)
    end
  end

  def ignored?(dir, path)
    _o, _e, status = Open3.capture3(GIT_ENV, 'git', 'check-ignore', '-q', '--no-index', path, chdir: dir)
    status.success?
  end

  def test_sync_unblocks_figs_pdf_and_subdir_and_keeps_root_pdf_ignored
    with_remote do |me, coauthor|
      write_files(me, '.gitignore' => "*.pdf\npdf/\n**/old/\n", 'paper.pdf' => "build\n",
                      'pdf/draft.pdf' => "draft\n", 'figs/fig1.pdf' => "f1\n", 'figs/fig1.ipe' => "ipe\n",
                      'figs/pdf/fig2.pdf' => "f2\n", 'figs/old/junk.pdf' => "old\n")
      out, err, status = run_tool('git_latex_sync', '--no-compile', dir: me)
      assert status.success?, err
      assert_match(/Updated \.gitignore/, out)
      assert_match(/Pushed/, out)

      git(coauthor, 'pull', '-q', '--no-rebase')
      %w[figs/fig1.pdf figs/fig1.ipe figs/pdf/fig2.pdf].each do |f|
        assert File.exist?(File.join(coauthor, f)), "#{f} must be pushed"
        refute ignored?(me, f), "#{f} must not be ignored"
      end
      %w[paper.pdf pdf/draft.pdf figs/old/junk.pdf].each do |f|
        refute File.exist?(File.join(coauthor, f)), "#{f} must stay ignored"
        assert ignored?(me, f), "#{f} must remain ignored"
      end

      out2, err2, status2 = run_tool('git_latex_sync', '--no-compile', dir: me)
      assert status2.success?, err2
      assert_match(/Up to date/, out2)
    end
  end

  def test_sync_fixes_wrong_order_and_blocked_figs_dir
    with_remote do |me, coauthor|
      write_files(me, '.gitignore' => "!**/figs/**/*.pdf\n*.pdf\n*.log\nfigs/\n",
                      'figs/diagram.pdf' => "diag\n", 'figs/build.log' => "log\n")
      _out, err, status = run_tool('git_latex_sync', '--no-compile', dir: me)
      assert status.success?, err

      lines = File.read(File.join(me, '.gitignore')).lines.map(&:chomp)
      assert_equal 1, lines.count('!**/figs/**/*.pdf')
      assert_operator lines.rindex('!**/figs/**/*.pdf'), :>, lines.rindex('*.pdf')

      git(coauthor, 'pull', '-q', '--no-rebase')
      assert File.exist?(File.join(coauthor, 'figs/diagram.pdf'))
      refute File.exist?(File.join(coauthor, 'figs/build.log'))
    end
  end

  def test_sync_unblocks_and_adds_julia_program_files
    with_remote do |me, coauthor|
      write_files(me, '.gitignore' => "julia/\n*.jl\n*.toml\n**/old/\n",
                      'julia/draw.jl' => "println(1)\n", 'julia/1/helper.jl' => "x = 1\n",
                      'julia/Project.toml' => "name = \"Figs\"\n", 'julia/run.sh' => "#!/bin/sh\n",
                      'julia/old/scratch.jl' => "old\n", 'scratch.jl' => "top\n")
      out, err, status = run_tool('git_latex_sync', '--no-compile', dir: me)
      assert status.success?, err
      assert_match(/Updated \.gitignore/, out)
      assert_match(/Pushed/, out)

      git(coauthor, 'pull', '-q', '--no-rebase')
      %w[julia/draw.jl julia/1/helper.jl julia/Project.toml julia/run.sh].each do |f|
        assert File.exist?(File.join(coauthor, f)), "#{f} must be pushed"
        refute ignored?(me, f), "#{f} must not be ignored"
      end
      %w[julia/old/scratch.jl scratch.jl].each do |f|
        refute File.exist?(File.join(coauthor, f)), "#{f} must stay ignored"
        assert ignored?(me, f), "#{f} must remain ignored"
      end

      out2, err2, status2 = run_tool('git_latex_sync', '--no-compile', dir: me)
      assert status2.success?, err2
      assert_match(/Up to date/, out2)
    end
  end

  def test_sync_unblocks_nested_gitignore_and_info_exclude
    with_remote do |me, coauthor|
      write_files(me, 'figs/.gitignore' => "*.pdf\n", 'figs/a.pdf' => "a\n", 'figs/b.png' => "b\n")
      File.write(File.join(me, '.git/info/exclude'), "*.png\n")
      _out, err, status = run_tool('git_latex_sync', '--no-compile', dir: me)
      assert status.success?, err

      git(coauthor, 'pull', '-q', '--no-rebase')
      assert File.exist?(File.join(coauthor, 'figs/a.pdf'))
      assert File.exist?(File.join(coauthor, 'figs/b.png'))
      assert_includes File.read(File.join(me, 'figs/.gitignore')), '!**/*.pdf'
      assert_includes File.read(File.join(me, '.gitignore')), '!**/figs/**/*.png'
    end
  end

  def test_sync_proactively_fixes_gitignore_for_existing_figs_dir
    with_remote do |me, _|
      write_files(me, '.gitignore' => "*.pdf\n", 'figs/existing.pdf' => "ok\n")
      git(me, 'add', '.gitignore')
      git(me, 'add', '-f', 'figs/existing.pdf')
      git(me, 'commit', '-qm', 'add existing')
      git(me, 'push', '-q', 'origin', 'master')

      out, err, status = run_tool('git_latex_sync', '--no-compile', dir: me)
      assert status.success?, err
      assert_match(/Updated \.gitignore/, out)
      refute ignored?(me, 'figs/future.pdf')

      out2, err2, status2 = run_tool('git_latex_sync', '--no-compile', dir: me)
      assert status2.success?, err2
      assert_match(/Up to date/, out2)
    end
  end

  def test_sync_unblocks_wildcard_figs_and_julia_patterns
    with_remote do |me, coauthor|
      write_files(me, '.gitignore' => "figs/*\njulia/**\n",
                      'figs/a.pdf' => "a\n", 'figs/pdf/b.pdf' => "b\n",
                      'julia/draw.jl' => "println(1)\n", 'julia/sub/helper.jl' => "x = 1\n")
      out, err, status = run_tool('git_latex_sync', '--no-compile', dir: me)
      assert status.success?, err
      assert_match(/Pushed/, out)

      git(coauthor, 'pull', '-q', '--no-rebase')
      %w[figs/a.pdf figs/pdf/b.pdf julia/draw.jl julia/sub/helper.jl].each do |f|
        assert File.exist?(File.join(coauthor, f)), "#{f} must be pushed"
        refute ignored?(me, f), "#{f} must not be ignored"
      end
    end
  end

  def test_sync_works_with_non_origin_remote
    with_remote do |me, coauthor|
      git(me, 'remote', 'rename', 'origin', 'overleaf')
      assert_equal 'overleaf', git(me, 'config', 'branch.master.remote').chomp
      edit_and_push(coauthor, 'one', 'ONE')
      File.write(File.join(me, 'intro.tex'), "local\n")

      out, err, status = run_tool('git_latex_sync', '--no-compile', dir: me)
      assert status.success?, err
      assert_match(/Coming from/, out)
      assert_match(/Pushed to/, out)

      git(coauthor, 'pull', '-q', '--no-rebase')
      assert_match(/ONE/, File.read(File.join(coauthor, 'paper.tex')))
      assert File.exist?(File.join(coauthor, 'intro.tex'))
    end
  end

  def test_sync_handles_non_utf8_tex_and_gitignore
    with_remote do |me, coauthor|
      bin = File.join(File.dirname(me), 'bin')
      FileUtils.mkdir_p(bin)
      builder = File.join(bin, 'l')
      File.write(builder, "#!/bin/sh\nexit 0\n")
      File.chmod(0o755, builder)

      File.binwrite(File.join(me, '.gitignore'), "# caf\xE9\n*.pdf\n".b)
      File.binwrite(File.join(me, 'paper.tex'), "\\documentclass{article}\n% caf\xE9\n".b)
      write_files(me, 'paper.pdf' => "pdf\n", 'figs/a.pdf' => "fig\n")
      git(me, 'add', 'paper.tex')
      git(me, 'commit', '-qm', 'latin1 tex')

      env = GIT_ENV.merge('PATH' => "#{bin}:#{ENV.fetch('PATH', '')}")
      out, err, status = Open3.capture3(env, RbConfig.ruby, File.join(TOOLS, 'git_latex_sync'),
                                        '--compile', chdir: me, stdin_data: '')
      assert status.success?, err
      assert_match(/compiling paper\.tex with l \.\.\. ok/, out)

      git(coauthor, 'pull', '-q', '--no-rebase')
      assert File.exist?(File.join(coauthor, 'figs/a.pdf'))
    end
  end
end
