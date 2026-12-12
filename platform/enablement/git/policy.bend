import Base

# Repository policy written in Bend2 (enforced by .githooks and CI).

def is_stream(+name: String) -> Bool:
  Bool.or(String.eq(name, "compiler"),
    Bool.or(String.eq(name, "d1"), String.eq(name, "platform")))

def markdown_allowed(+path: String) -> Bool:
  Bool.or(String.eq(path, "README.md"),
    Bool.or(String.eq(path, "AGENTS.md"),
      Bool.or(String.eq(path, "compiler/AGENTS.md"),
        Bool.or(String.eq(path, "d1/AGENTS.md"),
          String.eq(path, "platform/AGENTS.md")))))

def is_allowed_non_bend_prefix(+path: String) -> Bool:
  Bool.or(String.starts_with(path, "platform/enablement/"),
    Bool.or(String.eq(path, "compiler/enablement/verify.sh"),
      Bool.or(String.eq(path, "d1/enablement/verify.sh"),
        Bool.or(String.starts_with(path, ".githooks/"),
          String.starts_with(path, ".github/")))))

def is_code_ext(+path: String) -> Bool:
  Bool.or(String.ends_with(path, ".ts"),
    Bool.or(String.ends_with(path, ".js"),
      Bool.or(String.ends_with(path, ".mjs"),
        Bool.or(String.ends_with(path, ".py"),
          Bool.or(String.ends_with(path, ".sh"),
            String.ends_with(path, ".c"))))))

def non_bend_disallowed(+path: String) -> Bool:
  Bool.and(is_code_ext(path), Bool.not(is_allowed_non_bend_prefix(path)))

def dir_width_ok(is_root: Bool, count: Nat) -> Bool:
  match is_root:
    case True{}: Nat.is_le(count, 18n)
    case False{}: Nat.is_le(count, 12n)

def source_lines_ok(lines: Nat) -> Bool:
  Nat.is_le(lines, 600n)

def readme_bytes_ok(+bytes: Nat) -> Bool:
  Bool.and(Nat.is_gt(bytes, 0n), Nat.is_le(bytes, 65536n))

def parallel_forks_ok(found: Nat, required: Nat) -> Bool:
  Nat.is_ge(found, required)
