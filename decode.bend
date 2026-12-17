import Base
import ./compiler/schema.bend as S
import ./d1/decode.bend as D

def parse_batch_response(body: String) -> D.BatchResponse:
  D.parse_batch_response(body)

def row_text(row: D.Row, key: String) -> Maybe<&2, String>:
  D.row_text(row, key)

def row_nat(row: D.Row, key: String) -> Maybe<&2, Nat>:
  D.row_nat(row, key)

def row_u32(row: D.Row, key: String) -> Maybe<&2, U32>:
  D.row_u32(row, key)

def row_bool(row: D.Row, key: String) -> Maybe<&2, Bool>:
  D.row_bool(row, key)

def row_text_or(row: D.Row, key: String, fallback: String) -> String:
  D.row_text_or(row, key, fallback)

def row_nat_or(row: D.Row, key: String, fallback: Nat) -> Nat:
  D.row_nat_or(row, key, fallback)

def row_u32_or(row: D.Row, key: String, fallback: U32) -> U32:
  D.row_u32_or(row, key, fallback)

def get_text(row: D.Row, c: S.TextCol) -> Maybe<&2, String>:
  D.get_text(row, c)

def get_nat(row: D.Row, c: S.NatCol) -> Maybe<&2, Nat>:
  D.get_nat(row, c)

def get_u32(row: D.Row, c: S.U32Col) -> Maybe<&2, U32>:
  D.get_u32(row, c)

def get_bool(row: D.Row, c: S.BoolCol) -> Maybe<&2, Bool>:
  D.get_bool(row, c)

def get_text_or(row: D.Row, c: S.TextCol, fallback: String) -> String:
  D.get_text_or(row, c, fallback)

def get_nat_or(row: D.Row, c: S.NatCol, fallback: Nat) -> Nat:
  D.get_nat_or(row, c, fallback)

def get_u32_or(row: D.Row, c: S.U32Col, fallback: U32) -> U32:
  D.get_u32_or(row, c, fallback)

def result_rows(resp: D.BatchResponse, idx: Nat) -> List<&2, D.Row>:
  D.result_rows(resp, idx)

def first_rows(resp: D.BatchResponse) -> List<&2, D.Row>:
  D.first_rows(resp)

def par_map_rows(~A: Data, ~f: D.Row -> A, rows: List<&2, D.Row>) -> List<&2, A>:
  D.par_map_rows(~A, ~f, rows)

def row_int(row: D.Row, key: String) -> Maybe<&2, S.SignedInt>: D.row_int(row, key)
def get_int(row: D.Row, c: S.IntCol) -> Maybe<&2, S.SignedInt>: D.get_int(row, c)
def req_text(row: D.Row, c: S.TextCol) -> Result<&2, &2, String, String>: D.req_text(row, c)
def req_nat(row: D.Row, c: S.NatCol) -> Result<&2, &2, String, Nat>: D.req_nat(row, c)
def req_int(row: D.Row, c: S.IntCol) -> Result<&2, &2, String, S.SignedInt>: D.req_int(row, c)
def req_u32(row: D.Row, c: S.U32Col) -> Result<&2, &2, String, U32>: D.req_u32(row, c)
def req_bool(row: D.Row, c: S.BoolCol) -> Result<&2, &2, String, Bool>: D.req_bool(row, c)
def opt_text(row: D.Row, c: S.NullTextCol) -> Result<&2, &2, String, Maybe<&2, String>>: D.opt_text(row, c)
def opt_nat(row: D.Row, c: S.NullNatCol) -> Result<&2, &2, String, Maybe<&2, Nat>>: D.opt_nat(row, c)
def opt_int(row: D.Row, c: S.NullIntCol) -> Result<&2, &2, String, Maybe<&2, S.SignedInt>>: D.opt_int(row, c)
def opt_u32(row: D.Row, c: S.NullU32Col) -> Result<&2, &2, String, Maybe<&2, U32>>: D.opt_u32(row, c)
def opt_bool(row: D.Row, c: S.NullBoolCol) -> Result<&2, &2, String, Maybe<&2, Bool>>: D.opt_bool(row, c)
