## Java Tooling and Authorization

Follow the Java [GUIDELINES](~/prog/standards/java/GUIDELINES.md) and
[RATIONALE](~/prog/standards/java/RATIONALE.md). Code targets Java 21 or later
and is formatted with google-java-format; formatting changes go in their own commit.

Use the exact command forms when applicable:

| Command | Use |
|---|---|
| `rtk proxy java-audit --strict` | Depth, decision points, method/file size, idiom and trap audit |
| `rtk proxy java-static-analysis [directory]` | Checkstyle, PMD and osv-scanner (default) |
| `rtk proxy java-static-analysis --spotbugs` | SpotBugs on compiled classes (after the build) |
| `rtk proxy java-static-analysis --format` | google-java-format check; changes nothing |
| `rtk proxy ./gradlew build` | Compile, test and assemble through the Gradle wrapper |

Lifecycle scripts (`tools/build`, `tools/gate`, `tools/commit`, ...) are not yet
provided for Java; when a project adds them, the general rows of the other
languages' snippets apply unchanged.

Run routine audits, builds and tests for authorized work. Existing command approval
allows execution; it does not authorize unrelated commits, releases, installations,
or changes outside the task. Reuse authorization already given in the session. Keep
sandboxing and manual approval review enabled. Bootstrap analysis tools
(`java-install-tools`) only when the user authorizes it. Never enlarge a baseline or
add a suppression to hide a new finding.

Create every temporary file under `<tmpdir>/<user>/<project>/` (standards README,
"Temporary and cached files"): through the project's one helper that builds the base
directory, passing that base to `Files.createTempFile(dir, ...)` /
`Files.createTempDirectory(dir, ...)`. Never call them without a directory, never read
`java.io.tmpdir` elsewhere, and never name a literal `/tmp` path; java-audit rejects it
unless the line says `tmp-exempt: <reason>`. Tests use JUnit's `@TempDir`; the test
task points `java.io.tmpdir` into the build tree. Files reused across runs are caches:
put them under `$XDG_CACHE_HOME/<project>/`.
