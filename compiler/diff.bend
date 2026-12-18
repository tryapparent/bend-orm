import Base
import ./ast.bend as Ast
import ./compile.bend as Compile
import ./ddl.bend as Ddl
import ./migrate.bend as Mig
import ./parallel.bend as Par
import ./spec.bend as Spec

# Pure Bend2 declarative schema differ: (prev, next, hints) -> explicit Migration
# with destructive-change flags and automatic SQLite 4-step table rebuilds.

type RenameHint is Data:
  RenameTable{from_table: String, to_table: String}
  RenameColumn{table: String, from_col: String, to_col: String}

type DestructiveChange is Data:
  DropTableChange{table: String}
  DropColumnChange{table: String, col: String}

type DiffPlan is Data:
  DiffPlan{
    migration: Mig.Migration,
    destructive: List<&2, DestructiveChange>
  }

type TableDiff is Data:
  TableDiff{
    steps: List<&2, Mig.MigrationStep>,
    destructive: List<&2, DestructiveChange>
  }

type CopyPair is Data:
  CopyPair{
    dest_cols: List<&2, String>,
    src_cols: List<&2, String>
  }

# Accessors & safety guards
# -------------------------

def plan_migration(p: DiffPlan) -> Mig.Migration:
  match p:
    case DiffPlan{m, _}: m

def plan_destructive(p: DiffPlan) -> List<&2, DestructiveChange>:
  match p:
    case DiffPlan{_, ds}: ds

def has_destructive(p: DiffPlan) -> Bool:
  match p:
    case DiffPlan{_, ds}:
      match ds:
        case Nil{}: False{}
        case Con{_, _}: True{}

def safe_migration(p: DiffPlan) -> Maybe<&2, Mig.Migration>:
  match p:
    case DiffPlan{m, ds}:
      match ds:
        case Nil{}: Some{m}
        case Con{_, _}: None{}

# Small boolean / option helpers (Bend2 requires match on params/fields)
# ----------------------------------------------------------------------

def bool_eq(a: Bool, b: Bool) -> Bool:
  match a:
    case True{}: b
    case False{}: Bool.not(b)

def pick_str(cond: Bool, when_true: String, when_false: String) -> String:
  match cond:
    case True{}: when_true
    case False{}: when_false

def pick_bool(cond: Bool, when_true: Bool, when_false: Bool) -> Bool:
  match cond:
    case True{}: when_true
    case False{}: when_false

def pick_maybe_table(
  cond: Bool,
  t: Spec.TableSpec,
  fallback: Maybe<&2, Spec.TableSpec>
) -> Maybe<&2, Spec.TableSpec>:
  match cond:
    case True{}: Some{t}
    case False{}: fallback

def pick_maybe_index(
  cond: Bool,
  ix: Spec.IndexSpec,
  fallback: Maybe<&2, Spec.IndexSpec>
) -> Maybe<&2, Spec.IndexSpec>:
  match cond:
    case True{}: Some{ix}
    case False{}: fallback

def append_steps(a: List<&2, Mig.MigrationStep>, b: List<&2, Mig.MigrationStep>) -> List<&2, Mig.MigrationStep>:
  List.append(&2, Mig.MigrationStep, a, b)

def append_destr(a: List<&2, DestructiveChange>, b: List<&2, DestructiveChange>) -> List<&2, DestructiveChange>:
  List.append(&2, DestructiveChange, a, b)

def cons_step_if(cond: Bool, s: Mig.MigrationStep, rest: List<&2, Mig.MigrationStep>) -> List<&2, Mig.MigrationStep>:
  match cond:
    case True{}: Con{s, rest}
    case False{}: rest

def cons_destr_if(cond: Bool, d: DestructiveChange, rest: List<&2, DestructiveChange>) -> List<&2, DestructiveChange>:
  match cond:
    case True{}: Con{d, rest}
    case False{}: rest

# Lookup helpers
# --------------

def find_table(ts: List<&2, Spec.TableSpec>, +name: String) -> Maybe<&2, Spec.TableSpec>:
  match ts:
    case Nil{}: None{}
    case Con{t, rest}:
      match t:
        case Spec.TableSpec{+tn, cols, cs, ixs, strict}:
          pick_maybe_table(
            String.eq(tn, name),
            Spec.TableSpec{tn, cols, cs, ixs, strict},
            find_table(rest, name)
          )

def is_some_table(mt: Maybe<&2, Spec.TableSpec>) -> Bool:
  match mt:
    case None{}: False{}
    case Some{_}: True{}

def table_exists(ts: List<&2, Spec.TableSpec>, +name: String) -> Bool:
  is_some_table(find_table(ts, name))

def find_index(ixs: List<&2, Spec.IndexSpec>, +name: String) -> Maybe<&2, Spec.IndexSpec>:
  match ixs:
    case Nil{}: None{}
    case Con{ix, rest}:
      match ix:
        case Spec.IndexSpec{+ixn, uniq, cols, wp}:
          pick_maybe_index(
            String.eq(ixn, name),
            Spec.IndexSpec{ixn, uniq, cols, wp},
            find_index(rest, name)
          )

def is_some_col(mc: Maybe<&2, Spec.ColSpec>) -> Bool:
  match mc:
    case None{}: False{}
    case Some{_}: True{}

def col_exists(cs: List<&2, Spec.ColSpec>, +name: String) -> Bool:
  is_some_col(Spec.find_col(cs, name))

# Rename hint resolution
# ----------------------

def resolve_table_target(hints: List<&2, RenameHint>, +old_name: String) -> String:
  match hints:
    case Nil{}: old_name
    case Con{h, rest}:
      match h:
        case RenameTable{from_t, to_t}:
          pick_str(String.eq(from_t, old_name), to_t, resolve_table_target(rest, old_name))
        case RenameColumn{_, _, _}:
          resolve_table_target(rest, old_name)

def resolve_table_source(hints: List<&2, RenameHint>, +new_name: String) -> String:
  match hints:
    case Nil{}: new_name
    case Con{h, rest}:
      match h:
        case RenameTable{from_t, to_t}:
          pick_str(String.eq(to_t, new_name), from_t, resolve_table_source(rest, new_name))
        case RenameColumn{_, _, _}:
          resolve_table_source(rest, new_name)

def hint_matches_table(+ht: String, +old_t: String, +new_t: String) -> Bool:
  Bool.or(String.eq(ht, new_t), String.eq(ht, old_t))

def resolve_col_target(
  hints: List<&2, RenameHint>,
  +old_t: String,
  +new_t: String,
  +old_col: String
) -> String:
  match hints:
    case Nil{}: old_col
    case Con{h, rest}:
      match h:
        case RenameTable{_, _}:
          resolve_col_target(rest, old_t, new_t, old_col)
        case RenameColumn{ht, fc, tc}:
          pick_str(
            Bool.and(hint_matches_table(ht, old_t, new_t), String.eq(fc, old_col)),
            tc,
            resolve_col_target(rest, old_t, new_t, old_col)
          )

def resolve_col_source(
  hints: List<&2, RenameHint>,
  +old_t: String,
  +new_t: String,
  +new_col: String
) -> String:
  match hints:
    case Nil{}: new_col
    case Con{h, rest}:
      match h:
        case RenameTable{_, _}:
          resolve_col_source(rest, old_t, new_t, new_col)
        case RenameColumn{ht, fc, tc}:
          pick_str(
            Bool.and(hint_matches_table(ht, old_t, new_t), String.eq(tc, new_col)),
            fc,
            resolve_col_source(rest, old_t, new_t, new_col)
          )

# Canonical SQL comparison helpers
# --------------------------------

def render_col_body(c: Spec.ColSpec) -> String:
  match c:
    case Spec.ColSpec{_, kind, constraints}:
      Compile.stmt_sql(Compile.out_to_stmt(Ddl.compile_col_def(
        Ddl.ColDef{"_", Spec.col_kind_to_ddl_type(kind), constraints},
        Compile.st_init()
      )))

def col_body_eq(a: Spec.ColSpec, b: Spec.ColSpec) -> Bool:
  String.eq(render_col_body(a), render_col_body(b))

def render_table_constraints_sql(tcs: List<&2, Ddl.TableConstraint>) -> String:
  Compile.stmt_sql(Compile.out_to_stmt(Ddl.compile_table_constraints(tcs, Compile.st_init())))

def table_constraints_eq(a: List<&2, Ddl.TableConstraint>, b: List<&2, Ddl.TableConstraint>) -> Bool:
  String.eq(render_table_constraints_sql(a), render_table_constraints_sql(b))

def index_spec_eq(+table_name: String, a: Spec.IndexSpec, b: Spec.IndexSpec) -> Bool:
  String.eq(
    Ddl.render_ddl(Spec.index_to_create_ddl(True{}, table_name, a)),
    Ddl.render_ddl(Spec.index_to_create_ddl(True{}, table_name, b))
  )

# SQLite ALTER TABLE ADD COLUMN safety check
# ------------------------------------------
# SQLite allows ADD COLUMN iff the column has no PRIMARY KEY, no UNIQUE,
# and either is nullable (no NOT NULL) or has a non-NULL DEFAULT.

def has_not_null(cs: List<&2, Ddl.ColConstraint>) -> Bool:
  match cs:
    case Nil{}: False{}
    case Con{c, rest}:
      match c:
        case Ddl.CNotNull{}: True{}
        case _: has_not_null(rest)

def has_pk_or_unique(cs: List<&2, Ddl.ColConstraint>) -> Bool:
  match cs:
    case Nil{}: False{}
    case Con{c, rest}:
      match c:
        case Ddl.CPrimaryKey{}: True{}
        case Ddl.CPrimaryKeyAutoincrement{}: True{}
        case Ddl.CUnique{}: True{}
        case _: has_pk_or_unique(rest)

def has_non_null_default(cs: List<&2, Ddl.ColConstraint>) -> Bool:
  match cs:
    case Nil{}: False{}
    case Con{c, rest}:
      match c:
        case Ddl.CDefault{lit}:
          match lit:
            case Ast.LNull{}: has_non_null_default(rest)
            case _: True{}
        case _: has_non_null_default(rest)

def can_add_column_direct(c: Spec.ColSpec) -> Bool:
  match c:
    case Spec.ColSpec{_, _, +cs}:
      Bool.and(
        Bool.not(has_pk_or_unique(cs)),
        Bool.or(Bool.not(has_not_null(cs)), has_non_null_default(cs))
      )

# Column & table change analysis
# ------------------------------

def collect_dropped_cols(
  +old_t: String,
  +new_t: String,
  old_cols: List<&2, Spec.ColSpec>,
  +new_cols: List<&2, Spec.ColSpec>,
  +hints: List<&2, RenameHint>
) -> List<&2, DestructiveChange>:
  match old_cols:
    case Nil{}: Nil{}
    case Con{oc, rest}:
      +oc_name : String = Spec.col_spec_name(oc)
      target_name : String = resolve_col_target(hints, old_t, new_t, oc_name)
      cons_destr_if(
        Bool.not(col_exists(new_cols, target_name)),
        DropColumnChange{new_t, oc_name},
        collect_dropped_cols(old_t, new_t, rest, new_cols, hints)
      )

def check_new_col_needs_rebuild(
  +nc: Spec.ColSpec,
  found_old: Maybe<&2, Spec.ColSpec>
) -> Bool:
  match found_old:
    case None{}: Bool.not(can_add_column_direct(nc))
    case Some{oc}: Bool.not(col_body_eq(oc, nc))

def any_col_needs_rebuild(
  +old_t: String,
  +new_t: String,
  +old_cols: List<&2, Spec.ColSpec>,
  new_cols: List<&2, Spec.ColSpec>,
  +hints: List<&2, RenameHint>
) -> Bool:
  match new_cols:
    case Nil{}: False{}
    case Con{+nc, rest}:
      src_name : String = resolve_col_source(hints, old_t, new_t, Spec.col_spec_name(nc))
      found_old : Maybe<&2, Spec.ColSpec> = Spec.find_col(old_cols, src_name)
      pick_bool(
        check_new_col_needs_rebuild(nc, found_old),
        True{},
        any_col_needs_rebuild(old_t, new_t, old_cols, rest, hints)
      )

def list_non_empty(ds: List<&2, DestructiveChange>) -> Bool:
  match ds:
    case Nil{}: False{}
    case Con{_, _}: True{}

def cons_copy_pair_if(cond: Bool, dest_name: String, src_name: String, tail: CopyPair) -> CopyPair:
  match cond:
    case True{}:
      match tail:
        case CopyPair{ds, ss}: CopyPair{Con{dest_name, ds}, Con{src_name, ss}}
    case False{}: tail

def collect_copy_pair(
  +old_t: String,
  +new_t: String,
  +old_cols: List<&2, Spec.ColSpec>,
  new_cols: List<&2, Spec.ColSpec>,
  +hints: List<&2, RenameHint>
) -> CopyPair:
  match new_cols:
    case Nil{}: CopyPair{Nil{}, Nil{}}
    case Con{nc, rest}:
      +dest_name : String = Spec.col_spec_name(nc)
      +src_name : String = resolve_col_source(hints, old_t, new_t, dest_name)
      cons_copy_pair_if(
        col_exists(old_cols, src_name),
        dest_name,
        src_name,
        collect_copy_pair(old_t, new_t, old_cols, rest, hints)
      )

def collect_col_renames(+old_t: String, +new_t: String, +old_cols: List<&2, Spec.ColSpec>, new_cols: List<&2, Spec.ColSpec>, +hints: List<&2, RenameHint>) -> List<&2, Mig.MigrationStep>:
  match new_cols:
    case Nil{}: Nil{}
    case Con{nc, rest}:
      +dest_name : String = Spec.col_spec_name(nc)
      +src_name : String = resolve_col_source(hints, old_t, new_t, dest_name)
      renamed : Bool = Bool.and(Bool.not(String.eq(src_name, dest_name)), col_exists(old_cols, src_name))
      cons_step_if(renamed, Mig.MStepDdl{Ddl.AlterRenameColumn{new_t, src_name, dest_name}}, collect_col_renames(old_t, new_t, old_cols, rest, hints))

def collect_add_cols(+old_t: String, +new_t: String, +old_cols: List<&2, Spec.ColSpec>, new_cols: List<&2, Spec.ColSpec>, +hints: List<&2, RenameHint>) -> List<&2, Mig.MigrationStep>:
  match new_cols:
    case Nil{}: Nil{}
    case Con{+nc, rest}:
      src_name : String = resolve_col_source(hints, old_t, new_t, Spec.col_spec_name(nc))
      cons_step_if(Bool.not(col_exists(old_cols, src_name)), Mig.MStepDdl{Ddl.AlterAddColumn{new_t, Spec.col_spec_to_ddl(nc)}}, collect_add_cols(old_t, new_t, old_cols, rest, hints))

# Index diffing
# -------------

def should_drop_old_index(+table_name: String, old_ix: Spec.IndexSpec, found_new: Maybe<&2, Spec.IndexSpec>) -> Bool:
  match found_new:
    case None{}: True{}
    case Some{new_ix}: Bool.not(index_spec_eq(table_name, old_ix, new_ix))

def collect_drop_indexes(+table_name: String, old_ixs: List<&2, Spec.IndexSpec>, +new_ixs: List<&2, Spec.IndexSpec>) -> List<&2, Mig.MigrationStep>:
  match old_ixs:
    case Nil{}: Nil{}
    case Con{+oix, rest}:
      +ix_name : String = Spec.index_spec_name(oix)
      cons_step_if(should_drop_old_index(table_name, oix, find_index(new_ixs, ix_name)), Mig.MStepDdl{Ddl.DropIndex{True{}, ix_name}}, collect_drop_indexes(table_name, rest, new_ixs))

def should_create_new_index(+table_name: String, new_ix: Spec.IndexSpec, found_old: Maybe<&2, Spec.IndexSpec>) -> Bool:
  match found_old:
    case None{}: True{}
    case Some{old_ix}: Bool.not(index_spec_eq(table_name, old_ix, new_ix))

def collect_create_indexes(+table_name: String, +old_ixs: List<&2, Spec.IndexSpec>, new_ixs: List<&2, Spec.IndexSpec>) -> List<&2, Mig.MigrationStep>:
  match new_ixs:
    case Nil{}: Nil{}
    case Con{+nix, rest}:
      ix_name : String = Spec.index_spec_name(nix)
      cons_step_if(should_create_new_index(table_name, nix, find_index(old_ixs, ix_name)), Mig.MStepDdl{Spec.index_to_create_ddl(True{}, table_name, nix)}, collect_create_indexes(table_name, old_ixs, rest))

# Per-table diffing
# -----------------

def rebuild_from_pair(+old_name: String, +new_name: String, +new_t: Spec.TableSpec, pair: CopyPair, dropped_cols: List<&2, DestructiveChange>) -> TableDiff:
  match pair:
    case CopyPair{dest_cols, src_cols}:
      TableDiff{
        Mig.rebuild_table_mapped_steps(old_name, new_name, "__bend_rebuild_" ++ new_name, Spec.table_to_create_ddl(False{}, new_t), dest_cols, src_cols, Spec.table_to_index_ddls(True{}, new_t)),
        dropped_cols
      }

def merge_table_diffs(a: TableDiff, b: TableDiff) -> TableDiff:
  match a:
    case TableDiff{as_, ad}:
      match b:
        case TableDiff{bs, bd}: TableDiff{append_steps(as_, bs), append_destr(ad, bd)}

def cons_dropped_table(+dropped: Bool, +pt_name: String, tail: TableDiff) -> TableDiff:
  match tail:
    case TableDiff{ts, td}:
      TableDiff{
        cons_step_if(dropped, Mig.MStepDdl{Ddl.DropTable{True{}, pt_name}}, ts),
        cons_destr_if(dropped, DropTableChange{pt_name}, td)
      }

def build_diff_plan(version: String, name: String, combined: TableDiff) -> DiffPlan:
  match combined:
    case TableDiff{steps, destr}: DiffPlan{Mig.Migration{version, name, steps}, destr}

def emit_table_diff(needs_rebuild: Bool, +old_t: Spec.TableSpec, +new_t: Spec.TableSpec, +hints: List<&2, RenameHint>, dropped_cols: List<&2, DestructiveChange>) -> TableDiff:
  match needs_rebuild:
    case True{}:
      +old_name : String = Spec.table_spec_name(old_t)
      +new_name : String = Spec.table_spec_name(new_t)
      rebuild_from_pair(old_name, new_name, new_t, collect_copy_pair(old_name, new_name, Spec.table_spec_cols(old_t), Spec.table_spec_cols(new_t), hints), dropped_cols)
    case False{}:
      +old_name : String = Spec.table_spec_name(old_t)
      +new_name : String = Spec.table_spec_name(new_t)
      rename_step : List<&2, Mig.MigrationStep> = cons_step_if(Bool.not(String.eq(old_name, new_name)), Mig.MStepDdl{Ddl.AlterRenameTable{old_name, new_name}}, Nil{})
      col_renames : List<&2, Mig.MigrationStep> = collect_col_renames(old_name, new_name, Spec.table_spec_cols(old_t), Spec.table_spec_cols(new_t), hints)
      add_cols : List<&2, Mig.MigrationStep> = collect_add_cols(old_name, new_name, Spec.table_spec_cols(old_t), Spec.table_spec_cols(new_t), hints)
      drop_ixs : List<&2, Mig.MigrationStep> = collect_drop_indexes(new_name, Spec.table_spec_indexes(old_t), Spec.table_spec_indexes(new_t))
      create_ixs : List<&2, Mig.MigrationStep> = collect_create_indexes(new_name, Spec.table_spec_indexes(old_t), Spec.table_spec_indexes(new_t))
      TableDiff{append_steps(rename_step, append_steps(col_renames, append_steps(add_cols, append_steps(drop_ixs, create_ixs)))), dropped_cols}

def diff_existing_table(+old_t: Spec.TableSpec, +new_t: Spec.TableSpec, +hints: List<&2, RenameHint>) -> TableDiff:
  +old_name : String = Spec.table_spec_name(old_t)
  +new_name : String = Spec.table_spec_name(new_t)
  +old_cols : List<&2, Spec.ColSpec> = Spec.table_spec_cols(old_t)
  +new_cols : List<&2, Spec.ColSpec> = Spec.table_spec_cols(new_t)
  +dropped_cols : List<&2, DestructiveChange> = collect_dropped_cols(old_name, new_name, old_cols, new_cols, hints)
  strict_changed : Bool = Bool.not(bool_eq(Spec.table_spec_strict(old_t), Spec.table_spec_strict(new_t)))
  tcs_changed : Bool = Bool.not(table_constraints_eq(Spec.table_spec_constraints(old_t), Spec.table_spec_constraints(new_t)))
  cols_need_rebuild : Bool = any_col_needs_rebuild(old_name, new_name, old_cols, new_cols, hints)
  needs_rebuild : Bool = Bool.or(list_non_empty(dropped_cols), Bool.or(strict_changed, Bool.or(tcs_changed, cols_need_rebuild)))
  emit_table_diff(needs_rebuild, old_t, new_t, hints, dropped_cols)

def diff_one_next_table(found_old: Maybe<&2, Spec.TableSpec>, +new_t: Spec.TableSpec, +hints: List<&2, RenameHint>) -> TableDiff:
  match found_old:
    case None{}: TableDiff{Mig.ddl_list_to_steps(Spec.table_to_ddls(True{}, new_t)), Nil{}}
    case Some{old_t}: diff_existing_table(old_t, new_t, hints)

def diff_next_tables(+prev_tables: List<&2, Spec.TableSpec>, next_tables: List<&2, Spec.TableSpec>, +hints: List<&2, RenameHint>) -> TableDiff:
  match next_tables:
    case Nil{}: TableDiff{Nil{}, Nil{}}
    case Con{+nt, rest}:
      src_table : String = resolve_table_source(hints, Spec.table_spec_name(nt))
      merge_table_diffs(diff_one_next_table(find_table(prev_tables, src_table), nt, hints), diff_next_tables(prev_tables, rest, hints))

def collect_dropped_tables(prev_tables: List<&2, Spec.TableSpec>, +next_tables: List<&2, Spec.TableSpec>, +hints: List<&2, RenameHint>) -> TableDiff:
  match prev_tables:
    case Nil{}: TableDiff{Nil{}, Nil{}}
    case Con{pt, rest}:
      +pt_name : String = Spec.table_spec_name(pt)
      target_name : String = resolve_table_target(hints, pt_name)
      cons_dropped_table(Bool.not(table_exists(next_tables, target_name)), pt_name, collect_dropped_tables(rest, next_tables, hints))

# Topological FK dependency sorting
# ---------------------------------

def col_cs_fk_refs(cs: List<&2, Ddl.ColConstraint>) -> List<&2, String>:
  match cs:
    case Nil{}: Nil{}
    case Con{c, rest}:
      match c:
        case Ddl.CReferences{ref_t, _, _, _}: Con{ref_t, col_cs_fk_refs(rest)}
        case _: col_cs_fk_refs(rest)

def cols_fk_refs(cols: List<&2, Spec.ColSpec>) -> List<&2, String>:
  match cols:
    case Nil{}: Nil{}
    case Con{c, rest}: List.append(&2, String, col_cs_fk_refs(Spec.col_spec_constraints(c)), cols_fk_refs(rest))

def tcs_fk_refs(tcs: List<&2, Ddl.TableConstraint>) -> List<&2, String>:
  match tcs:
    case Nil{}: Nil{}
    case Con{tc, rest}:
      match tc:
        case Ddl.TcForeignKey{_, ref_t, _, _, _}: Con{ref_t, tcs_fk_refs(rest)}
        case _: tcs_fk_refs(rest)

def str_in_list(xs: List<&2, String>, +target: String) -> Bool:
  match xs:
    case Nil{}: False{}
    case Con{s, rest}: pick_bool(String.eq(s, target), True{}, str_in_list(rest, target))

def table_fk_refs(t: Spec.TableSpec) -> List<&2, String>:
  match t:
    case Spec.TableSpec{_, cols, tcs, _, _}: List.append(&2, String, cols_fk_refs(cols), tcs_fk_refs(tcs))

def refs_all_ready(refs: List<&2, String>, +self_name: String, +all_names: List<&2, String>, +done: List<&2, String>) -> Bool:
  match refs:
    case Nil{}: True{}
    case Con{+r, rest}:
      ok : Bool = Bool.or(String.eq(r, self_name), Bool.or(Bool.not(str_in_list(all_names, r)), str_in_list(done, r)))
      pick_bool(ok, refs_all_ready(rest, self_name, all_names, done), False{})

def table_names(ts: List<&2, Spec.TableSpec>) -> List<&2, String>:
  match ts:
    case Nil{}: Nil{}
    case Con{t, rest}: Con{Spec.table_spec_name(t), table_names(rest)}

def pick_table_cons(cond: Bool, t: Spec.TableSpec, tail: List<&2, Spec.TableSpec>) -> List<&2, Spec.TableSpec>:
  match cond:
    case True{}: Con{t, tail}
    case False{}: tail

type TableSplit is Data:
  TableSplit{ready: List<&2, Spec.TableSpec>, wait: List<&2, Spec.TableSpec>}

def split_ready_tables(ts: List<&2, Spec.TableSpec>, +all_names: List<&2, String>, +done: List<&2, String>, ready: List<&2, Spec.TableSpec>, wait: List<&2, Spec.TableSpec>) -> TableSplit:
  match ts:
    case Nil{}: TableSplit{List.reverse(&2, Spec.TableSpec, ready), List.reverse(&2, Spec.TableSpec, wait)}
    case Con{+t, rest}:
      +tn : String = Spec.table_spec_name(t)
      +is_ready : Bool = refs_all_ready(table_fk_refs(t), tn, all_names, done)
      split_ready_tables(rest, all_names, done, pick_table_cons(is_ready, t, ready), pick_table_cons(Bool.not(is_ready), t, wait))

def topo_sort_apply(sp: TableSplit, +done: List<&2, String>, cont: List<&2, Spec.TableSpec> -> List<&2, String> -> List<&2, Spec.TableSpec>) -> List<&2, Spec.TableSpec>:
  match sp:
    case TableSplit{ready, wait}:
      match ready:
        case Nil{}: wait
        case Con{rh, rt}:
          +rlist : List<&2, Spec.TableSpec> = Con{rh, rt}
          List.append(&2, Spec.TableSpec, rlist, cont(wait, List.append(&2, String, done, table_names(rlist))))

def topo_sort_go(fuel: Nat, rem: List<&2, Spec.TableSpec>, +all_names: List<&2, String>, +done: List<&2, String>) -> List<&2, Spec.TableSpec>:
  match fuel:
    case 0n: rem
    case 1n+p:
      match rem:
        case Nil{}: Nil{}
        case Con{h, t}:
          topo_sort_apply(split_ready_tables(Con{h, t}, all_names, done, Nil{}, Nil{}), done, next_rem => next_done => topo_sort_go(p, next_rem, all_names, next_done))

def topo_sort_tables(+ts: List<&2, Spec.TableSpec>) -> List<&2, Spec.TableSpec>:
  topo_sort_go(List.length(&2, Spec.TableSpec, ts), ts, table_names(ts), Nil{})

# Top-level schema differ (fork-join parallel across tables)
# ----------------------------------------------------------

type DiffCtx is Data:
  DiffCtx{tables: List<&2, Spec.TableSpec>, hints: List<&2, RenameHint>}

def diff_next_chunk(ctx: DiffCtx, xs: List<&2, Spec.TableSpec>) -> TableDiff:
  match ctx:
    case DiffCtx{prev_tables, hints}: diff_next_tables(prev_tables, xs, hints)

def drop_chunk(ctx: DiffCtx, xs: List<&2, Spec.TableSpec>) -> TableDiff:
  match ctx:
    case DiffCtx{next_tables, hints}: collect_dropped_tables(xs, next_tables, hints)

def par_diff_next_tables(prev_tables: List<&2, Spec.TableSpec>, next_tables: List<&2, Spec.TableSpec>, hints: List<&2, RenameHint>) -> TableDiff:
  Par.par_batch_ctx(~DiffCtx, ~Spec.TableSpec, ~TableDiff, ~c => xs => diff_next_chunk(c, xs), ~a => b => merge_table_diffs(a, b), 2n, DiffCtx{prev_tables, hints}, next_tables)

def par_collect_dropped_tables(prev_tables: List<&2, Spec.TableSpec>, next_tables: List<&2, Spec.TableSpec>, hints: List<&2, RenameHint>) -> TableDiff:
  Par.par_batch_ctx(~DiffCtx, ~Spec.TableSpec, ~TableDiff, ~c => xs => drop_chunk(c, xs), ~a => b => merge_table_diffs(a, b), 2n, DiffCtx{next_tables, hints}, prev_tables)

def diff_schema(prev: Spec.SchemaSpec, next: Spec.SchemaSpec, +hints: List<&2, RenameHint>, version: String, name: String) -> DiffPlan:
  +prev_ts : List<&2, Spec.TableSpec> = Spec.schema_spec_tables(prev)
  +next_ts : List<&2, Spec.TableSpec> = topo_sort_tables(Spec.schema_spec_tables(next))
  drop_order_prev : List<&2, Spec.TableSpec> = List.reverse(&2, Spec.TableSpec, topo_sort_tables(prev_ts))
  fwd drops = par_diff_next_tables(prev_ts, next_ts, hints) par_collect_dropped_tables(drop_order_prev, next_ts, hints)
  build_diff_plan(version, name, merge_table_diffs(fwd, drops))

def diff_migration(prev: Spec.SchemaSpec, next: Spec.SchemaSpec, +hints: List<&2, RenameHint>, version: String, name: String) -> Mig.Migration:
  plan_migration(diff_schema(prev, next, hints, version, name))
