import Base
import ./ast.bend as Ast
import ./compile.bend as Compile
import ./parallel.bend as Par

# Declarative SQLite / Cloudflare D1 DDL AST and pure compiler.
# Supports CREATE TABLE [IF NOT EXISTS] ... [STRICT], column/table constraints,
# CREATE [UNIQUE] INDEX [IF NOT EXISTS] ... [WHERE ...], ALTER TABLE ADD COLUMN
# / RENAME TO, DROP TABLE [IF EXISTS], and DROP INDEX [IF EXISTS].

type ColType is Data:
  TText{}
  TInteger{}
  TReal{}
  TBlob{}

type FkAction is Data:
  FkNoAction{}
  FkRestrict{}
  FkCascade{}
  FkSetNull{}
  FkSetDefault{}

type ColConstraint is Data:
  CNotNull{}
  CPrimaryKey{}
  CUnique{}
  CDefault{lit: Ast.Lit}
  CReferences{table: String, col: String, on_delete: Maybe<&2, FkAction>, on_update: Maybe<&2, FkAction>}
  CCheck{expr: Ast.Expr}

type ColDef is Data:
  ColDef{name: String, col_type: ColType, constraints: List<&2, ColConstraint>}

def col_def_name(cd: ColDef) -> String:
  match cd:
    case ColDef{name, _, _}: name

type TableConstraint is Data:
  TcPrimaryKey{cols: List<&2, String>}
  TcUnique{cols: List<&2, String>}
  TcForeignKey{
    cols: List<&2, String>,
    ref_table: String,
    ref_cols: List<&2, String>,
    on_delete: Maybe<&2, FkAction>,
    on_update: Maybe<&2, FkAction>
  }
  TcCheck{expr: Ast.Expr}

type DdlStmt is Data:
  CreateTable{
    if_not_exists: Bool,
    name: String,
    cols: List<&2, ColDef>,
    constraints: List<&2, TableConstraint>,
    strict: Bool
  }
  CreateIndex{
    unique: Bool,
    if_not_exists: Bool,
    name: String,
    table: String,
    cols: List<&2, String>,
    where_pred: Maybe<&2, Ast.Expr>
  }
  AlterAddColumn{
    table: String,
    col: ColDef
  }
  AlterRenameTable{
    table: String,
    new_name: String
  }
  AlterRenameColumn{
    table: String,
    old_col: String,
    new_col: String
  }
  DropTable{
    if_exists: Bool,
    name: String
  }
  DropIndex{
    if_exists: Bool,
    name: String
  }

# Rendering helpers
# -----------------

def render_col_type(t: ColType) -> String:
  match t:
    case TText{}: "TEXT"
    case TInteger{}: "INTEGER"
    case TReal{}: "REAL"
    case TBlob{}: "BLOB"

def render_fk_action(a: FkAction) -> String:
  match a:
    case FkNoAction{}: "NO ACTION"
    case FkRestrict{}: "RESTRICT"
    case FkCascade{}: "CASCADE"
    case FkSetNull{}: "SET NULL"
    case FkSetDefault{}: "SET DEFAULT"

def render_fk_clause(prefix: String, ma: Maybe<&2, FkAction>) -> String:
  match ma:
    case None{}: ""
    case Some{a}: prefix ++ render_fk_action(a)

def render_if_not_exists(flag: Bool) -> String:
  match flag:
    case True{}: "IF NOT EXISTS "
    case False{}: ""

def render_if_exists(flag: Bool) -> String:
  match flag:
    case True{}: "IF EXISTS "
    case False{}: ""

def render_unique_kw(flag: Bool) -> String:
  match flag:
    case True{}: "UNIQUE "
    case False{}: ""

def render_strict(flag: Bool) -> String:
  match flag:
    case True{}: " STRICT"
    case False{}: ""

def compile_col_constraint(c: ColConstraint, st: Compile.St) -> Compile.Out:
  match c:
    case CNotNull{}:
      Compile.Out{"NOT NULL", st}
    case CPrimaryKey{}:
      Compile.Out{"PRIMARY KEY", st}
    case CUnique{}:
      Compile.Out{"UNIQUE", st}
    case CDefault{lit}:
      Compile.Out{"DEFAULT " ++ Compile.render_lit(lit), st}
    case CReferences{table, col, on_del, on_upd}:
      Compile.Out{
        "REFERENCES " ++ Compile.quote_ident(table) ++ " (" ++ Compile.quote_ident(col) ++ ")"
          ++ render_fk_clause(" ON DELETE ", on_del)
          ++ render_fk_clause(" ON UPDATE ", on_upd),
        st
      }
    case CCheck{expr}:
      Compile.out_wrap(Compile.compile_expr(expr, st), "CHECK (", ")")

def compile_col_constraints(cs: List<&2, ColConstraint>, st: Compile.St) -> Compile.Out:
  match cs:
    case Nil{}: Compile.Out{"", st}
    case Con{c, rest}:
      Compile.out_bind(compile_col_constraint(c, st), s => st1 =>
        Compile.out_bind(compile_col_constraints(rest, st1), tail => st2 =>
          Compile.Out{Compile.join_pair(s, " ", tail), st2}))

def compile_col_def(cd: ColDef, st: Compile.St) -> Compile.Out:
  match cd:
    case ColDef{name, col_type, constraints}:
      head : String = Compile.quote_ident(name) ++ " " ++ render_col_type(col_type)
      Compile.out_bind(compile_col_constraints(constraints, st), csql => st1 =>
        Compile.Out{Compile.join_pair(head, " ", csql), st1})

def compile_col_defs(cds: List<&2, ColDef>, st: Compile.St) -> Compile.Out:
  match cds:
    case Nil{}: Compile.Out{"", st}
    case Con{cd, rest}:
      Compile.out_bind(compile_col_def(cd, st), s => st1 =>
        Compile.out_bind(compile_col_defs(rest, st1), tail => st2 =>
          Compile.Out{Compile.join_pair(s, ", ", tail), st2}))

def compile_table_constraint(tc: TableConstraint, st: Compile.St) -> Compile.Out:
  match tc:
    case TcPrimaryKey{cols}:
      Compile.Out{"PRIMARY KEY (" ++ Compile.join_idents(cols) ++ ")", st}
    case TcUnique{cols}:
      Compile.Out{"UNIQUE (" ++ Compile.join_idents(cols) ++ ")", st}
    case TcForeignKey{cols, ref_table, ref_cols, on_del, on_upd}:
      Compile.Out{
        "FOREIGN KEY (" ++ Compile.join_idents(cols) ++ ") REFERENCES "
          ++ Compile.quote_ident(ref_table) ++ " (" ++ Compile.join_idents(ref_cols) ++ ")"
          ++ render_fk_clause(" ON DELETE ", on_del)
          ++ render_fk_clause(" ON UPDATE ", on_upd),
        st
      }
    case TcCheck{expr}:
      Compile.out_wrap(Compile.compile_expr(expr, st), "CHECK (", ")")

def compile_table_constraints(tcs: List<&2, TableConstraint>, st: Compile.St) -> Compile.Out:
  match tcs:
    case Nil{}: Compile.Out{"", st}
    case Con{tc, rest}:
      Compile.out_bind(compile_table_constraint(tc, st), s => st1 =>
        Compile.out_bind(compile_table_constraints(rest, st1), tail => st2 =>
          Compile.Out{Compile.join_pair(s, ", ", tail), st2}))

def compile_ddl_st(d: DdlStmt, st: Compile.St) -> Compile.Out:
  match d:
    case CreateTable{if_not_exists, name, cols, constraints, strict}:
      Compile.out_bind(compile_col_defs(cols, st), col_sql => st1 =>
        Compile.out_bind(compile_table_constraints(constraints, st1), tc_sql => st2 =>
          Compile.Out{
            "CREATE TABLE " ++ render_if_not_exists(if_not_exists)
              ++ Compile.quote_ident(name) ++ " ("
              ++ Compile.join_pair(col_sql, ", ", tc_sql) ++ ")"
              ++ render_strict(strict),
            st2
          }))
    case CreateIndex{unique, if_not_exists, name, table, cols, where_pred}:
      Compile.out_bind(Compile.compile_maybe_expr(" WHERE ", where_pred, st), where_sql => st1 =>
        Compile.Out{
          "CREATE " ++ render_unique_kw(unique) ++ "INDEX "
            ++ render_if_not_exists(if_not_exists)
            ++ Compile.quote_ident(name) ++ " ON "
            ++ Compile.quote_ident(table) ++ " ("
            ++ Compile.join_idents(cols) ++ ")"
            ++ where_sql,
          st1
        })
    case AlterAddColumn{table, col}:
      Compile.out_bind(compile_col_def(col, st), col_sql => st1 =>
        Compile.Out{"ALTER TABLE " ++ Compile.quote_ident(table) ++ " ADD COLUMN " ++ col_sql, st1})
    case AlterRenameTable{table, new_name}:
      Compile.Out{"ALTER TABLE " ++ Compile.quote_ident(table) ++ " RENAME TO " ++ Compile.quote_ident(new_name), st}
    case AlterRenameColumn{table, old_col, new_col}:
      Compile.Out{
        "ALTER TABLE " ++ Compile.quote_ident(table) ++ " RENAME COLUMN "
          ++ Compile.quote_ident(old_col) ++ " TO " ++ Compile.quote_ident(new_col),
        st
      }
    case DropTable{if_exists, name}:
      Compile.Out{"DROP TABLE " ++ render_if_exists(if_exists) ++ Compile.quote_ident(name), st}
    case DropIndex{if_exists, name}:
      Compile.Out{"DROP INDEX " ++ render_if_exists(if_exists) ++ Compile.quote_ident(name), st}

def compile_ddl(d: DdlStmt) -> Ast.SqlStmt:
  Compile.out_to_stmt(compile_ddl_st(d, Compile.st_init()))

def render_ddl(d: DdlStmt) -> String:
  Compile.stmt_sql(compile_ddl(d))

def compile_ddl_all(ds: List<&2, DdlStmt>) -> List<&2, Ast.SqlStmt>:
  match ds:
    case Nil{}: Nil{}
    case Con{d, rest}: Con{compile_ddl(d), compile_ddl_all(rest)}

def par_compile_ddl_all(ds: List<&2, DdlStmt>) -> List<&2, Ast.SqlStmt>:
  Par.par_batch(
    ~DdlStmt,
    ~List<&2, Ast.SqlStmt>,
    ~xs => compile_ddl_all(xs),
    ~a => b => List.append(&2, Ast.SqlStmt, a, b),
    4n,
    ds
  )
