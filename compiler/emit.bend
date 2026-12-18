import Base
import ./ast.bend as Ast
import ./compile.bend as Compile
import ./ddl.bend as Ddl
import ./diff.bend as Diff
import ./migrate.bend as Mig
import ./parallel.bend as Par

# Reviewable SQL preview & Bend2 source code emitter for generated migrations.
# Lets developers and agents diff (prev, next), inspect destructive-change
# warnings and SQL preview, and emit explicit versioned Bend2 migration code.

def render_destructive_warning(prefix: String, d: Diff.DestructiveChange) -> String:
  match d:
    case Diff.DropTableChange{t}:
      prefix ++ "WARNING: DESTRUCTIVE DROP TABLE " ++ Compile.quote_ident(t)
        ++ " (add RenameTable hint if this is a rename)\n"
    case Diff.DropColumnChange{t, c}:
      prefix ++ "WARNING: DESTRUCTIVE DROP COLUMN " ++ Compile.quote_ident(t) ++ "."
        ++ Compile.quote_ident(c) ++ " (add RenameColumn hint if this is a rename)\n"

def render_destructive_warnings(+prefix: String, ds: List<&2, Diff.DestructiveChange>) -> String:
  match ds:
    case Nil{}: ""
    case Con{d, rest}:
      render_destructive_warning(prefix, d) ++ render_destructive_warnings(prefix, rest)

def render_diff_sql_preview(plan: Diff.DiffPlan) -> String:
  match plan:
    case Diff.DiffPlan{m, ds}:
      render_destructive_warnings("-- ", ds) ++ Mig.render_migration_sql(m)

# Bend2 string literal escaping
# -----------------------------

def escape_nl(eq: Bool, ch: Char, tail: String) -> String:
  match eq:
    case True{}: "\\n" ++ tail
    case False{}: SCon{ch, tail}

def escape_quote(eq: Bool, +ch: Char, tail: String) -> String:
  match eq:
    case True{}: "\\\"" ++ tail
    case False{}: escape_nl(Char.is_eq(ch, '\n'), ch, tail)

def escape_backslash(eq: Bool, +ch: Char, tail: String) -> String:
  match eq:
    case True{}: "\\\\" ++ tail
    case False{}: escape_quote(Char.is_eq(ch, '"'), ch, tail)

def escape_bend_chars(s: String) -> String:
  match s:
    case SNil{}: ""
    case SCon{+ch, rest}:
      escape_backslash(Char.is_eq(ch, '\\'), ch, escape_bend_chars(rest))

def bend_str(s: String) -> String:
  "\"" ++ escape_bend_chars(s) ++ "\""

def bend_bool(b: Bool) -> String:
  match b:
    case True{}: "True{}"
    case False{}: "False{}"

def bend_str_list_items(xs: List<&2, String>) -> String:
  match xs:
    case Nil{}: ""
    case Con{s, rest}:
      Compile.join_pair(bend_str(s), ", ", bend_str_list_items(rest))

def bend_str_list(xs: List<&2, String>) -> String:
  match xs:
    case Nil{}: "Nil{}"
    case Con{s, rest}: "[" ++ bend_str_list_items(Con{s, rest}) ++ "]"

def map_cons_maybe(c: String, m: Maybe<&2, List<&2, String>>) -> Maybe<&2, List<&2, String>>:
  match m:
    case None{}: None{}
    case Some{rest}: Some{Con{c, rest}}

def plain_index_cols(keys: List<&2, Ddl.IndexKey>) -> Maybe<&2, List<&2, String>>:
  match keys:
    case Nil{}: Some{Nil{}}
    case Con{k, rest}:
      match k:
        case Ddl.IxCol{c, None{}}: map_cons_maybe(c, plain_index_cols(rest))
        case _: None{}

def emit_create_index_step(mcols: Maybe<&2, List<&2, String>>, uniq: Bool, name: String, tbl: String, fallback: String) -> String:
  match mcols:
    case None{}: fallback
    case Some{cols}:
      match uniq:
        case False{}:
          "    Ddl.step_ddl(Ddl.create_index_if_not_exists(" ++ bend_str(name) ++ ", " ++ bend_str(tbl) ++ ", " ++ bend_str_list(cols) ++ "))"
        case True{}:
          "    Ddl.step_ddl(Ddl.create_unique_index_if_not_exists(" ++ bend_str(name) ++ ", " ++ bend_str(tbl) ++ ", " ++ bend_str_list(cols) ++ "))"

def emit_ddl_step(d: Ddl.DdlStmt) -> String:
  match d:
    case Ddl.AlterRenameTable{t, new_t}:
      "    Ddl.step_ddl(Ddl.alter_rename_table(" ++ bend_str(t) ++ ", " ++ bend_str(new_t) ++ "))"
    case Ddl.AlterRenameColumn{t, oc, nc}:
      "    Ddl.step_ddl(Ddl.alter_rename_column(" ++ bend_str(t) ++ ", " ++ bend_str(oc) ++ ", " ++ bend_str(nc) ++ "))"
    case Ddl.DropTable{True{}, name}:
      "    Ddl.step_ddl(Ddl.drop_table_if_exists(" ++ bend_str(name) ++ "))"
    case Ddl.DropTable{False{}, name}:
      "    Ddl.step_ddl(Ddl.drop_table(" ++ bend_str(name) ++ "))"
    case Ddl.DropIndex{True{}, name}:
      "    Ddl.step_ddl(Ddl.drop_index_if_exists(" ++ bend_str(name) ++ "))"
    case Ddl.DropIndex{False{}, name}:
      "    Ddl.step_ddl(Ddl.drop_index(" ++ bend_str(name) ++ "))"
    case Ddl.DropTrigger{True{}, name}:
      "    Ddl.step_ddl(Ddl.drop_trigger_if_exists(" ++ bend_str(name) ++ "))"
    case Ddl.DropTrigger{False{}, name}:
      "    Ddl.step_ddl(Ddl.drop_trigger(" ++ bend_str(name) ++ "))"
    case Ddl.CreateIndex{+uniq, True{}, +name, +tbl, +keys, None{}}:
      emit_create_index_step(
        plain_index_cols(keys),
        uniq,
        name,
        tbl,
        "    Ddl.step_query(Orm.raw(" ++ bend_str(Ddl.render_ddl(Ddl.CreateIndex{uniq, True{}, name, tbl, keys, None{}})) ++ ", Nil{}))"
      )
    case other:
      "    Ddl.step_query(Orm.raw(" ++ bend_str(Ddl.render_ddl(other)) ++ ", Nil{}))"

def emit_one_step(s: Mig.MigrationStep) -> String:
  match s:
    case Mig.MStepDdl{d}: emit_ddl_step(d)
    case Mig.MStepQuery{q}:
      "    Ddl.step_query(Orm.raw(" ++ bend_str(Compile.stmt_sql(Compile.compile(q))) ++ ", Nil{}))"

def bend_step_lines(xs: List<&2, Mig.MigrationStep>) -> String:
  match xs:
    case Nil{}: ""
    case Con{s, rest}:
      Compile.join_pair(emit_one_step(s), ",\n", bend_step_lines(rest))

def par_bend_step_lines(xs: List<&2, Mig.MigrationStep>) -> String:
  Par.par_batch(
    ~Mig.MigrationStep,
    ~String,
    ~chunk => bend_step_lines(chunk),
    ~a => b => Compile.join_pair(a, ",\n", b),
    4n,
    xs
  )

def emit_steps_body(xs: List<&2, Mig.MigrationStep>) -> String:
  match xs:
    case Nil{}: "Nil{}"
    case Con{s, rest}: "[\n" ++ par_bend_step_lines(Con{s, rest}) ++ "\n  ]"

def emit_migration_bend(fn_name: String, m: Mig.Migration) -> String:
  match m:
    case Mig.Migration{+ver, +name, steps}:
      "# Generated migration: " ++ ver ++ "_" ++ name ++ "\n"
        ++ "def " ++ fn_name ++ "() -> MigT.Migration:\n"
        ++ "  Ddl.migration(" ++ bend_str(ver) ++ ", " ++ bend_str(name) ++ ", "
        ++ emit_steps_body(steps) ++ ")\n"

def emit_diff_bend(fn_name: String, plan: Diff.DiffPlan) -> String:
  match plan:
    case Diff.DiffPlan{m, ds}:
      render_destructive_warnings("# ", ds) ++ emit_migration_bend(fn_name, m)
