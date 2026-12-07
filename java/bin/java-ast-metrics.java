// java-ast-metrics.java - AST metrics extractor used by java-audit.
//
// Usage: java java-ast-metrics.java [--prod|--test] FILE... [--prod|--test] FILE...
//
// --prod / --test mark whether the files that follow are production or test sources.
// Parses every file with the javac parser of the running JDK (module jdk.compiler, no
// compilation, no classpath) and prints one tab-separated record per line:
//
//   FILE  path  total_lines  test(0|1)
//   DEF   path  name  first_line  last_line  code_lines  depth  branches  params  flags
//   FIND  path  line  warn|trap  rule  message
//   ERR   path  message
//
// flags is a comma-separated list of test, override, ctor (or "-"). The policy (limits,
// tiers, exit codes) lives in java-audit; this file only measures.
//
// Metric definitions:
// - depth: nesting of if, for, enhanced for, while, do, switch (statement or expression),
//   try, catch, finally, synchronized and lambda bodies. An else-if chain stays at the
//   level of its first if; a plain block {} adds nothing.
// - branches: one decision point for each if (including the if of an else-if), loop,
//   catch, conditional ?: and case guard (case X when c); a switch counts once whatever
//   its number of cases (flat switch exemption). Boolean operators do not count.
// - code_lines: lines from the declaration (its first annotation) to the closing brace
//   that hold code; blank lines and comment-only lines do not count.
// Methods of anonymous and local classes are measured separately and add nothing to the
// depth or branches of the method that contains them; lambdas belong to their method.

import com.sun.source.tree.BlockTree;
import com.sun.source.tree.BreakTree;
import com.sun.source.tree.CaseTree;
import com.sun.source.tree.CatchTree;
import com.sun.source.tree.ClassTree;
import com.sun.source.tree.CompilationUnitTree;
import com.sun.source.tree.ConditionalExpressionTree;
import com.sun.source.tree.ContinueTree;
import com.sun.source.tree.DoWhileLoopTree;
import com.sun.source.tree.EnhancedForLoopTree;
import com.sun.source.tree.ExpressionTree;
import com.sun.source.tree.ForLoopTree;
import com.sun.source.tree.IfTree;
import com.sun.source.tree.LambdaExpressionTree;
import com.sun.source.tree.LineMap;
import com.sun.source.tree.LiteralTree;
import com.sun.source.tree.MemberSelectTree;
import com.sun.source.tree.MethodInvocationTree;
import com.sun.source.tree.MethodTree;
import com.sun.source.tree.ReturnTree;
import com.sun.source.tree.StatementTree;
import com.sun.source.tree.SwitchExpressionTree;
import com.sun.source.tree.SwitchTree;
import com.sun.source.tree.SynchronizedTree;
import com.sun.source.tree.ThrowTree;
import com.sun.source.tree.Tree;
import com.sun.source.tree.TryTree;
import com.sun.source.tree.UnionTypeTree;
import com.sun.source.tree.VariableTree;
import com.sun.source.tree.WhileLoopTree;
import com.sun.source.tree.YieldTree;
import com.sun.source.util.JavacTask;
import com.sun.source.util.SourcePositions;
import com.sun.source.util.TreeScanner;
import com.sun.source.util.Trees;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Path;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.BitSet;
import java.util.Deque;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.regex.Pattern;
import javax.tools.Diagnostic;
import javax.tools.DiagnosticCollector;
import javax.tools.JavaCompiler;
import javax.tools.JavaFileObject;
import javax.tools.StandardJavaFileManager;
import javax.tools.ToolProvider;

public class JavaAstMetrics {
  static final Set<String> GENERIC_CATCH =
      Set.of("Exception", "Throwable", "RuntimeException", "Error");
  static final Set<String> TEST_ANNOTATIONS =
      Set.of("Test", "ParameterizedTest", "RepeatedTest", "TestFactory", "TestTemplate");
  static final Pattern OPTIONAL_TYPE = Pattern.compile("^(java\\.util\\.)?Optional(<.*>)?$");
  static final String ALLOW_STDOUT = "java-audit: allow-stdout";

  public static void main(String[] args) throws IOException {
    JavaCompiler compiler = ToolProvider.getSystemJavaCompiler();
    if (compiler == null) {
      System.err.println("java-ast-metrics: needs a JDK (module jdk.compiler), not a JRE");
      System.exit(2);
    }
    List<Path> files = new ArrayList<>();
    Set<Path> tests = new HashSet<>();
    boolean test = false;
    for (String arg : args) {
      switch (arg) {
        case "--test" -> test = true;
        case "--prod" -> test = false;
        default -> {
          Path path = Path.of(arg).toAbsolutePath().normalize();
          files.add(path);
          if (test) {
            tests.add(path);
          }
        }
      }
    }
    if (files.isEmpty()) {
      return;
    }
    Map<Path, String> given = new HashMap<>();
    for (String arg : args) {
      if (!arg.startsWith("--")) {
        given.put(Path.of(arg).toAbsolutePath().normalize(), arg);
      }
    }
    StringBuilder out = new StringBuilder();
    DiagnosticCollector<JavaFileObject> diagnostics = new DiagnosticCollector<>();
    try (StandardJavaFileManager manager =
        compiler.getStandardFileManager(diagnostics, Locale.ROOT, StandardCharsets.UTF_8)) {
      JavacTask task =
          (JavacTask)
              compiler.getTask(
                  null,
                  manager,
                  diagnostics,
                  List.of("-proc:none", "-Xlint:none"),
                  null,
                  manager.getJavaFileObjectsFromPaths(files));
      Iterable<? extends CompilationUnitTree> units = task.parse();
      Map<Path, String> errors = parseErrors(diagnostics);
      SourcePositions positions = Trees.instance(task).getSourcePositions();
      for (CompilationUnitTree unit : units) {
        Path path = Path.of(unit.getSourceFile().toUri()).toAbsolutePath().normalize();
        String name = given.getOrDefault(path, path.toString());
        if (errors.containsKey(path)) {
          out.append(record("ERR", name, errors.get(path)));
          continue;
        }
        new Measurer(unit, positions, name, tests.contains(path), out).measure();
      }
    }
    System.out.print(out);
  }

  static Map<Path, String> parseErrors(DiagnosticCollector<JavaFileObject> diagnostics) {
    Map<Path, String> errors = new HashMap<>();
    for (Diagnostic<? extends JavaFileObject> d : diagnostics.getDiagnostics()) {
      if (d.getKind() != Diagnostic.Kind.ERROR || d.getSource() == null) {
        continue;
      }
      Path path = Path.of(d.getSource().toUri()).toAbsolutePath().normalize();
      errors.putIfAbsent(path, "line " + d.getLineNumber() + ": " + d.getMessage(Locale.ROOT));
    }
    return errors;
  }

  static String clean(Object value) {
    return String.valueOf(value).replaceAll("[\\t\\r\\n]+", " ");
  }

  static String record(String kind, Object... fields) {
    StringBuilder line = new StringBuilder(kind);
    for (Object field : fields) {
      line.append('\t').append(clean(field));
    }
    return line.append('\n').toString();
  }

  /** Metrics of one method or constructor while its body is scanned. */
  static final class Context {
    final String name;
    final String rawName;
    int depth;
    int maxDepth;
    int branches;

    Context(String name, String rawName) {
      this.name = name;
      this.rawName = rawName;
    }
  }

  /** Scans one compilation unit, printing FILE, DEF and FIND records. */
  static final class Measurer extends TreeScanner<Void, Void> {
    // Marks a class body: code there belongs to no method of the enclosing scope.
    static final Context BARRIER = new Context("", "");

    final CompilationUnitTree unit;
    final SourcePositions positions;
    final LineMap lineMap;
    final String path;
    final boolean test;
    final StringBuilder out;
    final String text;
    final String[] lines;
    final boolean allowStdout;
    final BitSet codeLines = new BitSet();
    final Deque<Context> contexts = new ArrayDeque<>();
    final Deque<String> classes = new ArrayDeque<>();

    Measurer(
        CompilationUnitTree unit,
        SourcePositions positions,
        String path,
        boolean test,
        StringBuilder out)
        throws IOException {
      this.unit = unit;
      this.positions = positions;
      this.lineMap = unit.getLineMap();
      this.path = path;
      this.test = test;
      this.out = out;
      this.text = unit.getSourceFile().getCharContent(true).toString();
      this.lines = text.split("\n", -1);
      this.allowStdout = text.contains(ALLOW_STDOUT);
    }

    void measure() {
      int total = lines.length - (text.endsWith("\n") || text.isEmpty() ? 1 : 0);
      out.append(record("FILE", path, total, test ? 1 : 0));
      scan(unit, null);
    }

    // --- positions and code lines ------------------------------------------

    int line(long position) {
      return (int) lineMap.getLineNumber(position);
    }

    int startLine(Tree tree) {
      return line(positions.getStartPosition(unit, tree));
    }

    int endLine(Tree tree) {
      return line(Math.max(0, positions.getEndPosition(unit, tree) - 1));
    }

    String sourceLine(int number) {
      return number >= 1 && number <= lines.length ? lines[number - 1] : "";
    }

    @Override
    public Void scan(Tree tree, Void unused) {
      if (tree == null) {
        return null;
      }
      long start = positions.getStartPosition(unit, tree);
      long end = positions.getEndPosition(unit, tree);
      if (start >= 0) {
        codeLines.set(line(start));
      }
      if (end > 0) {
        codeLines.set(line(end - 1));
      }
      if (tree instanceof LiteralTree && start >= 0 && end > 0) {
        codeLines.set(line(start), line(end - 1) + 1);
      }
      return super.scan(tree, unused);
    }

    // --- method contexts ---------------------------------------------------

    Context active() {
      Context top = contexts.peek();
      return top == null || top == BARRIER ? null : top;
    }

    void branch() {
      Context context = active();
      if (context != null) {
        context.branches++;
      }
    }

    void nest(Tree tree) {
      Context context = active();
      if (context != null) {
        context.depth++;
        context.maxDepth = Math.max(context.maxDepth, context.depth);
      }
      scan(tree, null);
      if (context != null) {
        context.depth--;
      }
    }

    void nestAll(List<? extends Tree> trees) {
      Context context = active();
      if (context != null) {
        context.depth++;
        context.maxDepth = Math.max(context.maxDepth, context.depth);
      }
      scan(trees, null);
      if (context != null) {
        context.depth--;
      }
    }

    void find(Tree tree, String severity, String rule, String message) {
      out.append(record("FIND", path, startLine(tree), severity, rule, message));
    }

    String qualified(String name) {
      List<String> parts = new ArrayList<>();
      classes.descendingIterator().forEachRemaining(parts::add);
      parts.add(name);
      return String.join(".", parts);
    }

    @Override
    public Void visitClass(ClassTree node, Void unused) {
      String simple = node.getSimpleName().toString();
      classes.push(simple.isEmpty() ? "<anon>" : simple);
      contexts.push(BARRIER);
      for (Tree member : node.getMembers()) {
        if (member instanceof VariableTree field) {
          checkOptional(field, "field");
        }
      }
      super.visitClass(node, unused);
      contexts.pop();
      classes.pop();
      return null;
    }

    @Override
    public Void visitMethod(MethodTree node, Void unused) {
      node.getParameters().forEach(parameter -> checkOptional(parameter, "parameter"));
      if (node.getBody() == null) {
        return super.visitMethod(node, unused);
      }
      boolean ctor = node.getName().contentEquals("<init>");
      String raw = ctor ? classes.peek() : node.getName().toString();
      Context context = new Context(qualified(raw), raw);
      contexts.push(context);
      super.visitMethod(node, unused);
      contexts.pop();
      int first = startLine(node);
      int last = endLine(node);
      int code = codeLines.get(first, last + 1).cardinality();
      out.append(
          record(
              "DEF",
              path,
              context.name,
              first,
              last,
              code,
              context.maxDepth,
              context.branches,
              node.getParameters().size(),
              flags(node, ctor)));
      return null;
    }

    String flags(MethodTree node, boolean ctor) {
      List<String> flags = new ArrayList<>();
      Set<String> annotations = new HashSet<>();
      node.getModifiers()
          .getAnnotations()
          .forEach(a -> annotations.add(lastSegment(a.getAnnotationType().toString())));
      if (annotations.stream().anyMatch(TEST_ANNOTATIONS::contains)) {
        flags.add("test");
      }
      if (annotations.contains("Override")) {
        flags.add("override");
      }
      if (ctor) {
        flags.add("ctor");
      }
      return flags.isEmpty() ? "-" : String.join(",", flags);
    }

    static String lastSegment(String name) {
      int dot = name.lastIndexOf('.');
      return dot < 0 ? name : name.substring(dot + 1);
    }

    // --- control flow --------------------------------------------------------

    @Override
    public Void visitIf(IfTree node, Void unused) {
      branch();
      scan(node.getCondition(), null);
      nest(node.getThenStatement());
      StatementTree otherwise = node.getElseStatement();
      if (otherwise == null) {
        return null;
      }
      if (terminal(node.getThenStatement())) {
        find(node, "warn", "else-after-terminal",
            "else after a branch that ends in return/throw/break/continue; dedent it");
      }
      if (otherwise instanceof IfTree) {
        scan(otherwise, null);
      } else {
        nest(otherwise);
      }
      return null;
    }

    static boolean terminal(StatementTree statement) {
      if (statement instanceof BlockTree block) {
        List<? extends StatementTree> body = block.getStatements();
        return !body.isEmpty() && terminal(body.get(body.size() - 1));
      }
      return statement instanceof ReturnTree
          || statement instanceof ThrowTree
          || statement instanceof BreakTree
          || statement instanceof ContinueTree
          || statement instanceof YieldTree;
    }

    @Override
    public Void visitForLoop(ForLoopTree node, Void unused) {
      branch();
      scan(node.getInitializer(), null);
      scan(node.getCondition(), null);
      scan(node.getUpdate(), null);
      nest(node.getStatement());
      return null;
    }

    @Override
    public Void visitEnhancedForLoop(EnhancedForLoopTree node, Void unused) {
      branch();
      scan(node.getVariable(), null);
      scan(node.getExpression(), null);
      nest(node.getStatement());
      return null;
    }

    @Override
    public Void visitWhileLoop(WhileLoopTree node, Void unused) {
      branch();
      scan(node.getCondition(), null);
      nest(node.getStatement());
      return null;
    }

    @Override
    public Void visitDoWhileLoop(DoWhileLoopTree node, Void unused) {
      branch();
      nest(node.getStatement());
      scan(node.getCondition(), null);
      return null;
    }

    @Override
    public Void visitSwitch(SwitchTree node, Void unused) {
      branch();
      scan(node.getExpression(), null);
      nestAll(node.getCases());
      return null;
    }

    @Override
    public Void visitSwitchExpression(SwitchExpressionTree node, Void unused) {
      branch();
      scan(node.getExpression(), null);
      nestAll(node.getCases());
      return null;
    }

    @Override
    public Void visitCase(CaseTree node, Void unused) {
      if (node.getGuard() != null) {
        branch();
      }
      return super.visitCase(node, unused);
    }

    @Override
    public Void visitTry(TryTree node, Void unused) {
      scan(node.getResources(), null);
      nest(node.getBlock());
      for (CatchTree handler : node.getCatches()) {
        branch();
        checkCatch(handler);
        nest(handler);
      }
      nest(node.getFinallyBlock());
      return null;
    }

    @Override
    public Void visitConditionalExpression(ConditionalExpressionTree node, Void unused) {
      branch();
      return super.visitConditionalExpression(node, unused);
    }

    @Override
    public Void visitLambdaExpression(LambdaExpressionTree node, Void unused) {
      scan(node.getParameters(), null);
      nest(node.getBody());
      return null;
    }

    @Override
    public Void visitSynchronized(SynchronizedTree node, Void unused) {
      scan(node.getExpression(), null);
      nest(node.getBlock());
      return null;
    }

    // --- idiom and trap rules -----------------------------------------------

    void checkCatch(CatchTree handler) {
      BlockTree block = handler.getBlock();
      if (block.getStatements().isEmpty() && !hasComment(block)) {
        find(handler, "trap", "empty-catch",
            "empty catch block swallows the exception; handle it or explain why in a comment");
      }
      Tree type = handler.getParameter().getType();
      List<? extends Tree> alternatives =
          type instanceof UnionTypeTree union ? union.getTypeAlternatives() : List.of(type);
      boolean generic =
          alternatives.stream().anyMatch(t -> GENERIC_CATCH.contains(lastSegment(t.toString())));
      int at = startLine(handler);
      if (generic && !(marked(at, "boundary:") || marked(at - 1, "boundary:"))) {
        find(handler, "trap", "generic-catch",
            "catch of " + type + " outside a documented boundary; catch specific exceptions "
                + "or add // boundary: <reason>");
      }
    }

    boolean hasComment(BlockTree block) {
      int start = (int) positions.getStartPosition(unit, block);
      int end = (int) positions.getEndPosition(unit, block);
      String inside = text.substring(Math.max(0, start), Math.max(start, end));
      return inside.contains("//") || inside.contains("/*");
    }

    boolean marked(int lineNumber, String marker) {
      return sourceLine(lineNumber).contains(marker);
    }

    void checkOptional(VariableTree variable, String role) {
      Tree type = variable.getType();
      if (type != null && OPTIONAL_TYPE.matcher(type.toString()).matches()) {
        find(variable, "warn", "optional-" + role,
            "Optional " + role + " '" + variable.getName()
                + "'; use Optional only as a return type");
      }
    }

    @Override
    public Void visitMemberSelect(MemberSelectTree node, Void unused) {
      String selected = node.toString();
      boolean stdout = selected.equals("System.out") || selected.equals("System.err");
      Context context = active();
      boolean inMain = context != null && context.rawName.equals("main");
      if (stdout && !test && !allowStdout && !inMain) {
        find(node, "warn", "system-out",
            selected + " outside main(); log with System.Logger or mark a CLI file with // "
                + ALLOW_STDOUT);
      }
      return super.visitMemberSelect(node, unused);
    }

    @Override
    public Void visitMethodInvocation(MethodInvocationTree node, Void unused) {
      String callee = node.getMethodSelect().toString();
      List<? extends ExpressionTree> arguments = node.getArguments();
      boolean literalFirst = !arguments.isEmpty() && arguments.get(0) instanceof LiteralTree;
      boolean noDirectory =
          (callee.endsWith("File.createTempFile") && !callee.endsWith("Files.createTempFile")
                  && arguments.size() == 2)
              || (callee.endsWith("Files.createTempFile") && (arguments.size() == 2 || literalFirst))
              || (callee.endsWith("Files.createTempDirectory")
                  && (arguments.size() == 1 || literalFirst));
      if (noDirectory && !test && !marked(startLine(node), "tmp-exempt:")) {
        find(node, "trap", "tmp-file",
            callee + " without a directory; pass a base under the project's temporary tree");
      }
      return super.visitMethodInvocation(node, unused);
    }

    @Override
    public Void visitLiteral(LiteralTree node, Void unused) {
      if (node.getValue() instanceof String value && !marked(startLine(node), "tmp-exempt:")) {
        boolean literalTmp = value.equals("/tmp") || value.startsWith("/tmp/");
        if (literalTmp || (value.equals("java.io.tmpdir") && !test)) {
          find(node, "trap", "tmp-file",
              "literal \"" + value + "\"; create temporary files through the project's helper");
        }
      }
      return super.visitLiteral(node, unused);
    }
  }
}
