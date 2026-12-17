import Base
import bend-kit-bytes@0.3.3.3/bytes.bend as Bytes
import bend-kit-json@0.7.3.2/json.bend as Json
import ../compiler/schema.bend as S
import ../compiler/parallel.bend as Par

# Data-kinded (&2) representation of decoded SQL/D1 rows so callers never
# have to manually thread or drop affine Json.Val values.
type Cell is Data:
  CNull{}
  CBool{value: Bool}
  CNum{raw: String}
  CText{value: String}
  CJson{raw: String}

type RowField is Data:
  RowField{key: String, cell: Cell}

type Row is Data:
  Row{fields: List<&2, RowField>}

type ResultSet is Data:
  ResultSet{rows: List<&2, Row>}

type BatchResponse is Data:
  BatchOk{results: List<&2, ResultSet>}
  BatchErr{error: String}

# Parse unsigned integer strings into Nat / U32.
def digit_u32_if(ok: Bool, ch: U32) -> Maybe<&2, U32>:
  match ok:
    case True{}: Some{(ch - 48 : U32)}
    case False{}: None{}

def digit_u32(+ch: U32) -> Maybe<&2, U32>:
  digit_u32_if(((ch >= 48 : U32) && (ch <= 57 : U32) : Bool), ch)

def combine_u32(acc: Maybe<&2, U32>, d: Maybe<&2, U32>) -> Maybe<&2, U32>:
  match acc:
    case None{}: None{}
    case Some{a}:
      match d:
        case None{}: None{}
        case Some{v}: Some{((a * 10 : U32) + v : U32)}

def parse_u32_go(s: String, acc: Maybe<&2, U32>, seen: Bool) -> Maybe<&2, U32>:
  match s:
    case SNil{}:
      match seen:
        case True{}: acc
        case False{}: None{}
    case SCon{ch, rest}:
      parse_u32_go(rest, combine_u32(acc, digit_u32(Char.to_u32(ch))), True{})

def parse_u32(s: String) -> Maybe<&2, U32>:
  parse_u32_go(s, Some{0}, False{})

def combine_nat(acc: Maybe<&2, Nat>, d: Maybe<&2, U32>) -> Maybe<&2, Nat>:
  match acc:
    case None{}: None{}
    case Some{a}:
      match d:
        case None{}: None{}
        case Some{v}: Some{Nat.add(Nat.mul(a, 10n), U32.to_nat(v))}

def parse_nat_go(s: String, acc: Maybe<&2, Nat>, seen: Bool) -> Maybe<&2, Nat>:
  match s:
    case SNil{}:
      match seen:
        case True{}: acc
        case False{}: None{}
    case SCon{ch, rest}:
      parse_nat_go(rest, combine_nat(acc, digit_u32(Char.to_u32(ch))), True{})

def parse_nat(s: String) -> Maybe<&2, Nat>:
  parse_nat_go(s, Some{0n}, False{})

def wrap_signed(neg: Bool, m: Maybe<&2, Nat>) -> Maybe<&2, S.SignedInt>:
  match m:
    case None{}: None{}
    case Some{mag}: Some{S.SignedInt{neg, mag}}

def parse_int_sign(is_neg: Bool, ch: Char, rest: String) -> Maybe<&2, S.SignedInt>:
  match is_neg:
    case True{}: wrap_signed(True{}, parse_nat(rest))
    case False{}: wrap_signed(False{}, parse_nat(SCon{ch, rest}))

def parse_int(s: String) -> Maybe<&2, S.SignedInt>:
  match s:
    case SNil{}: None{}
    case SCon{+ch, rest}: parse_int_sign(Char.is_eq(ch, '-'), ch, rest)

# Convert affine Json.Val into Data-kinded Cell / Row / BatchResponse.
def json_to_cell(v: Json.Val) -> Cell:
  match v:
    case Json.Null{}: CNull{}
    case Json.Flag{b}: CBool{b}
    case Json.Num{b}: CNum{Bytes.to_string(b)}
    case Json.Str{b}: CText{Bytes.to_string(b)}
    case Json.Arr{xs}: CJson{Bytes.to_string(Json.encode.bytes(Json.Arr{xs}))}
    case Json.Obj{kvs}: CJson{Bytes.to_string(Json.encode.bytes(Json.Obj{kvs}))}

def drop_json(v: Json.Val) -> Unit:
  _ = json_to_cell(v)
  Unit{}

def json_kvs_to_fields(kvs: List<&1, Bytes.Bytes & Json.Val>) -> List<&2, RowField>:
  match kvs:
    case Nil{}: Nil{}
    case Con{(kb, v), rest}:
      Con{RowField{Bytes.to_string(kb), json_to_cell(v)}, json_kvs_to_fields(rest)}

def json_to_row(v: Json.Val) -> Row:
  match v:
    case Json.Obj{kvs}: Row{json_kvs_to_fields(kvs)}
    case Json.Null{}: Row{Nil{}}
    case Json.Flag{_}: Row{Nil{}}
    case Json.Num{b}:
      _ = Bytes.to_string(b)
      Row{Nil{}}
    case Json.Str{b}:
      _ = Bytes.to_string(b)
      Row{Nil{}}
    case Json.Arr{xs}:
      _ = drop_json(Json.Arr{xs})
      Row{Nil{}}

def json_arr_to_rows(xs: List<&1, Json.Val>) -> List<&2, Row>:
  match xs:
    case Nil{}: Nil{}
    case Con{v, rest}: Con{json_to_row(v), json_arr_to_rows(rest)}

def extract_rows_from_val(v: Json.Val) -> List<&2, Row>:
  match v:
    case Json.Arr{xs}: json_arr_to_rows(xs)
    case Json.Null{}: Nil{}
    case Json.Flag{_}: Nil{}
    case Json.Num{b}:
      _ = Bytes.to_string(b)
      Nil{}
    case Json.Str{b}:
      _ = Bytes.to_string(b)
      Nil{}
    case Json.Obj{kvs}:
      _ = drop_json(Json.Obj{kvs})
      Nil{}

def pick_result_rows_if(hit: Bool, v: Json.Val, acc: List<&2, Row>) -> List<&2, Row>:
  match hit:
    case True{}: extract_rows_from_val(v)
    case False{}:
      _ = drop_json(v)
      acc

def fold_result_obj(kvs: List<&1, Bytes.Bytes & Json.Val>, acc: List<&2, Row>) -> List<&2, Row>:
  match kvs:
    case Nil{}: acc
    case Con{(kb, v), rest}:
      fold_result_obj(rest, pick_result_rows_if(String.eq(Bytes.to_string(kb), "results"), v, acc))

def json_to_result_set(v: Json.Val) -> ResultSet:
  match v:
    case Json.Obj{kvs}: ResultSet{fold_result_obj(kvs, Nil{})}
    case Json.Null{}: ResultSet{Nil{}}
    case Json.Flag{_}: ResultSet{Nil{}}
    case Json.Num{b}:
      _ = Bytes.to_string(b)
      ResultSet{Nil{}}
    case Json.Str{b}:
      _ = Bytes.to_string(b)
      ResultSet{Nil{}}
    case Json.Arr{xs}:
      _ = drop_json(Json.Arr{xs})
      ResultSet{Nil{}}

def json_arr_to_result_sets(xs: List<&1, Json.Val>) -> List<&2, ResultSet>:
  match xs:
    case Nil{}: Nil{}
    case Con{v, rest}: Con{json_to_result_set(v), json_arr_to_result_sets(rest)}

def extract_result_sets(v: Json.Val) -> List<&2, ResultSet>:
  match v:
    case Json.Arr{xs}: json_arr_to_result_sets(xs)
    case Json.Null{}: Nil{}
    case Json.Flag{_}: Nil{}
    case Json.Num{b}:
      _ = Bytes.to_string(b)
      Nil{}
    case Json.Str{b}:
      _ = Bytes.to_string(b)
      Nil{}
    case Json.Obj{kvs}:
      _ = drop_json(Json.Obj{kvs})
      Nil{}

type EnvAcc is Data:
  EnvAcc{ok: Bool, err: String, sets: List<&2, ResultSet>}

def cell_as_bool(c: Cell, fallback: Bool) -> Bool:
  match c:
    case CBool{b}: b
    case CNull{}: fallback
    case CNum{_}: fallback
    case CText{_}: fallback
    case CJson{_}: fallback

def cell_as_text(c: Cell, fallback: String) -> String:
  match c:
    case CText{s}: s
    case CNull{}: fallback
    case CBool{_}: fallback
    case CNum{_}: fallback
    case CJson{_}: fallback

def apply_env_error(hit: Bool, v: Json.Val, acc: EnvAcc) -> EnvAcc:
  match hit:
    case True{}:
      match acc:
        case EnvAcc{ok, _, sets}:
          EnvAcc{ok, cell_as_text(json_to_cell(v), "d1_error"), sets}
    case False{}:
      _ = drop_json(v)
      acc

def apply_env_results(hit: Bool, +k: String, v: Json.Val, acc: EnvAcc) -> EnvAcc:
  match hit:
    case True{}:
      match acc:
        case EnvAcc{ok, err, _}:
          EnvAcc{ok, err, extract_result_sets(v)}
    case False{}:
      apply_env_error(String.eq(k, "error"), v, acc)

def apply_env_ok(hit: Bool, +k: String, v: Json.Val, acc: EnvAcc) -> EnvAcc:
  match hit:
    case True{}:
      match acc:
        case EnvAcc{_, err, sets}:
          EnvAcc{cell_as_bool(json_to_cell(v), False{}), err, sets}
    case False{}:
      apply_env_results(String.eq(k, "results"), k, v, acc)

def fold_env_kvs(kvs: List<&1, Bytes.Bytes & Json.Val>, acc: EnvAcc) -> EnvAcc:
  match kvs:
    case Nil{}: acc
    case Con{(kb, v), rest}:
      +k : String = Bytes.to_string(kb)
      fold_env_kvs(rest, apply_env_ok(String.eq(k, "ok"), k, v, acc))

def env_to_response(acc: EnvAcc) -> BatchResponse:
  match acc:
    case EnvAcc{ok, err, sets}:
      match ok:
        case True{}: BatchOk{sets}
        case False{}: BatchErr{err}

def parse_batch_val(v: Json.Val) -> BatchResponse:
  match v:
    case Json.Obj{kvs}:
      env_to_response(fold_env_kvs(kvs, EnvAcc{False{}, "d1_batch_failed", Nil{}}))
    case Json.Null{}: BatchErr{"invalid_response"}
    case Json.Flag{_}: BatchErr{"invalid_response"}
    case Json.Num{b}:
      _ = Bytes.to_string(b)
      BatchErr{"invalid_response"}
    case Json.Str{b}:
      _ = Bytes.to_string(b)
      BatchErr{"invalid_response"}
    case Json.Arr{xs}:
      _ = drop_json(Json.Arr{xs})
      BatchErr{"invalid_response"}

def parse_batch_maybe(m: Maybe<&1, Json.Val>) -> BatchResponse:
  match m:
    case None{}: BatchErr{"invalid_json"}
    case Some{v}: parse_batch_val(v)

def parse_batch_response(body: String) -> BatchResponse:
  parse_batch_maybe(Json.parse.bytes(Bytes.from_string(body)))

# Row field lookups (Data-kinded, freely repeatable)
# --------------------------------------------------

def lookup_pick(hit: Bool, c: Cell, tail: Maybe<&2, Cell>) -> Maybe<&2, Cell>:
  match hit:
    case True{}: Some{c}
    case False{}: tail

def lookup_fields(fields: List<&2, RowField>, +key: String) -> Maybe<&2, Cell>:
  match fields:
    case Nil{}: None{}
    case Con{f, rest}:
      match f:
        case RowField{k, c}:
          lookup_pick(String.eq(k, key), c, lookup_fields(rest, key))

def row_cell(row: Row, key: String) -> Maybe<&2, Cell>:
  match row:
    case Row{fields}: lookup_fields(fields, key)

def cell_to_text(c: Cell) -> Maybe<&2, String>:
  match c:
    case CText{s}: Some{s}
    case CNull{}: None{}
    case CBool{_}: None{}
    case CNum{_}: None{}
    case CJson{_}: None{}

def cell_to_nat(c: Cell) -> Maybe<&2, Nat>:
  match c:
    case CNum{raw}: parse_nat(raw)
    case CText{s}: parse_nat(s)
    case CNull{}: None{}
    case CBool{_}: None{}
    case CJson{_}: None{}

def cell_to_u32(c: Cell) -> Maybe<&2, U32>:
  match c:
    case CNum{raw}: parse_u32(raw)
    case CText{s}: parse_u32(s)
    case CNull{}: None{}
    case CBool{_}: None{}
    case CJson{_}: None{}

def bool_from_zero_flag(is_zero: Bool) -> Maybe<&2, Bool>:
  match is_zero:
    case True{}: Some{False{}}
    case False{}: Some{True{}}

def cell_to_bool(c: Cell) -> Maybe<&2, Bool>:
  match c:
    case CBool{b}: Some{b}
    case CNum{raw}: bool_from_zero_flag(String.eq(raw, "0"))
    case CNull{}: None{}
    case CText{_}: None{}
    case CJson{_}: None{}

def maybe_cell_text(m: Maybe<&2, Cell>) -> Maybe<&2, String>:
  match m:
    case None{}: None{}
    case Some{c}: cell_to_text(c)

def maybe_cell_nat(m: Maybe<&2, Cell>) -> Maybe<&2, Nat>:
  match m:
    case None{}: None{}
    case Some{c}: cell_to_nat(c)

def maybe_cell_u32(m: Maybe<&2, Cell>) -> Maybe<&2, U32>:
  match m:
    case None{}: None{}
    case Some{c}: cell_to_u32(c)

def maybe_cell_bool(m: Maybe<&2, Cell>) -> Maybe<&2, Bool>:
  match m:
    case None{}: None{}
    case Some{c}: cell_to_bool(c)

def row_text(row: Row, key: String) -> Maybe<&2, String>:
  maybe_cell_text(row_cell(row, key))

def row_nat(row: Row, key: String) -> Maybe<&2, Nat>:
  maybe_cell_nat(row_cell(row, key))

def row_u32(row: Row, key: String) -> Maybe<&2, U32>:
  maybe_cell_u32(row_cell(row, key))

def row_bool(row: Row, key: String) -> Maybe<&2, Bool>:
  maybe_cell_bool(row_cell(row, key))

def row_text_or(row: Row, key: String, fallback: String) -> String:
  Maybe.default(&2, String, row_text(row, key), fallback)

def row_nat_or(row: Row, key: String, fallback: Nat) -> Nat:
  Maybe.default(&2, Nat, row_nat(row, key), fallback)

def row_u32_or(row: Row, key: String, fallback: U32) -> U32:
  Maybe.default(&2, U32, row_u32(row, key), fallback)

def result_set_rows(rs: ResultSet) -> List<&2, Row>:
  match rs:
    case ResultSet{rows}: rows

def maybe_result_rows(m: Maybe<&2, ResultSet>) -> List<&2, Row>:
  match m:
    case None{}: Nil{}
    case Some{rs}: result_set_rows(rs)

def result_rows(resp: BatchResponse, idx: Nat) -> List<&2, Row>:
  match resp:
    case BatchErr{_}: Nil{}
    case BatchOk{sets}:
      maybe_result_rows(List.get(&2, ResultSet, sets, idx))

def first_rows(resp: BatchResponse) -> List<&2, Row>:
  result_rows(resp, 0n)

# Typed column-descriptor row lookups
# -----------------------------------

def get_text(row: Row, c: S.TextCol) -> Maybe<&2, String>:
  row_text(row, S.text_col_name(c))

def get_nat(row: Row, c: S.NatCol) -> Maybe<&2, Nat>:
  row_nat(row, S.nat_col_name(c))

def get_u32(row: Row, c: S.U32Col) -> Maybe<&2, U32>:
  row_u32(row, S.u32_col_name(c))

def get_bool(row: Row, c: S.BoolCol) -> Maybe<&2, Bool>:
  row_bool(row, S.bool_col_name(c))

def get_text_or(row: Row, c: S.TextCol, fallback: String) -> String:
  row_text_or(row, S.text_col_name(c), fallback)

def get_nat_or(row: Row, c: S.NatCol, fallback: Nat) -> Nat:
  row_nat_or(row, S.nat_col_name(c), fallback)

def get_u32_or(row: Row, c: S.U32Col, fallback: U32) -> U32:
  row_u32_or(row, S.u32_col_name(c), fallback)

def map_rows_seq(~A: Data, ~f: Row -> A, rows: List<&2, Row>) -> List<&2, A>:
  match rows:
    case Nil{}: Nil{}
    case Con{r, rest}: Con{f(r), map_rows_seq(~A, ~f, rest)}

# Fork-join parallel projection over decoded Data rows.
def par_map_rows(~A: Data, ~f: Row -> A, rows: List<&2, Row>) -> List<&2, A>:
  Par.par_batch(
    ~Row,
    ~List<&2, A>,
    ~xs => map_rows_seq(~A, ~f, xs),
    ~a => b => List.append(&2, A, a, b),
    16n,
    rows
  )

# Signed integer & Result-based typed decoders with column-level error messages
# -----------------------------------------------------------------------------

def cell_kind_name(c: Cell) -> String:
  match c:
    case CNull{}: "NULL"
    case CBool{_}: "BOOL"
    case CNum{_}: "NUM"
    case CText{_}: "TEXT"
    case CJson{_}: "JSON"

def cell_to_int(c: Cell) -> Maybe<&2, S.SignedInt>:
  match c:
    case CNum{raw}: parse_int(raw)
    case CText{s}: parse_int(s)
    case _: None{}

def maybe_cell_int(m: Maybe<&2, Cell>) -> Maybe<&2, S.SignedInt>:
  match m:
    case None{}: None{}
    case Some{c}: cell_to_int(c)

def row_int(row: Row, key: String) -> Maybe<&2, S.SignedInt>:
  maybe_cell_int(row_cell(row, key))

def get_int(row: Row, c: S.IntCol) -> Maybe<&2, S.SignedInt>:
  row_int(row, S.int_col_name(c))

def req_err(col: String, expected: String, mc: Maybe<&2, Cell>) -> String:
  match mc:
    case None{}: "decode:" ++ col ++ ":missing"
    case Some{c}: "decode:" ++ col ++ ":expected_" ++ expected ++ "_got_" ++ cell_kind_name(c)

def finish_req(-A: Data, col: String, expected: String, mc: Maybe<&2, Cell>, parsed: Maybe<&2, A>) -> Result<&2, &2, String, A>:
  match parsed:
    case Some{v}: Done{v}
    case None{}: Fail{req_err(col, expected, mc)}

def finish_opt(-A: Data, col: String, expected: String, mc: Maybe<&2, Cell>, parsed: Maybe<&2, A>) -> Result<&2, &2, String, Maybe<&2, A>>:
  match mc:
    case None{}: Done{None{}}
    case Some{c}:
      match c:
        case CNull{}: Done{None{}}
        case other:
          match parsed:
            case Some{v}: Done{Some{v}}
            case None{}: Fail{"decode:" ++ col ++ ":expected_" ++ expected ++ "_got_" ++ cell_kind_name(other)}

def req_text(row: Row, c: S.TextCol) -> Result<&2, &2, String, String>:
  +k : String = S.text_col_name(c)
  +mc : Maybe<&2, Cell> = row_cell(row, k)
  finish_req(String, k, "TEXT", mc, maybe_cell_text(mc))

def req_nat(row: Row, c: S.NatCol) -> Result<&2, &2, String, Nat>:
  +k : String = S.nat_col_name(c)
  +mc : Maybe<&2, Cell> = row_cell(row, k)
  finish_req(Nat, k, "NAT", mc, maybe_cell_nat(mc))

def req_int(row: Row, c: S.IntCol) -> Result<&2, &2, String, S.SignedInt>:
  +k : String = S.int_col_name(c)
  +mc : Maybe<&2, Cell> = row_cell(row, k)
  finish_req(S.SignedInt, k, "INT", mc, maybe_cell_int(mc))

def req_u32(row: Row, c: S.U32Col) -> Result<&2, &2, String, U32>:
  +k : String = S.u32_col_name(c)
  +mc : Maybe<&2, Cell> = row_cell(row, k)
  finish_req(U32, k, "U32", mc, maybe_cell_u32(mc))

def req_bool(row: Row, c: S.BoolCol) -> Result<&2, &2, String, Bool>:
  +k : String = S.bool_col_name(c)
  +mc : Maybe<&2, Cell> = row_cell(row, k)
  finish_req(Bool, k, "BOOL", mc, maybe_cell_bool(mc))

def opt_text(row: Row, c: S.NullTextCol) -> Result<&2, &2, String, Maybe<&2, String>>:
  +k : String = S.null_text_col_name(c)
  +mc : Maybe<&2, Cell> = row_cell(row, k)
  finish_opt(String, k, "TEXT", mc, maybe_cell_text(mc))

def opt_nat(row: Row, c: S.NullNatCol) -> Result<&2, &2, String, Maybe<&2, Nat>>:
  +k : String = S.null_nat_col_name(c)
  +mc : Maybe<&2, Cell> = row_cell(row, k)
  finish_opt(Nat, k, "NAT", mc, maybe_cell_nat(mc))

def opt_int(row: Row, c: S.NullIntCol) -> Result<&2, &2, String, Maybe<&2, S.SignedInt>>:
  +k : String = S.null_int_col_name(c)
  +mc : Maybe<&2, Cell> = row_cell(row, k)
  finish_opt(S.SignedInt, k, "INT", mc, maybe_cell_int(mc))

def opt_u32(row: Row, c: S.NullU32Col) -> Result<&2, &2, String, Maybe<&2, U32>>:
  +k : String = S.null_u32_col_name(c)
  +mc : Maybe<&2, Cell> = row_cell(row, k)
  finish_opt(U32, k, "U32", mc, maybe_cell_u32(mc))

def opt_bool(row: Row, c: S.NullBoolCol) -> Result<&2, &2, String, Maybe<&2, Bool>>:
  +k : String = S.null_bool_col_name(c)
  +mc : Maybe<&2, Cell> = row_cell(row, k)
  finish_opt(Bool, k, "BOOL", mc, maybe_cell_bool(mc))
