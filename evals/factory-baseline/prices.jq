def price($m): if ($m // "") | test("opus") then [4, 20] elif ($m // "") | test("sonnet") then [2, 10]
    elif ($m // "") | test("haiku") then [0.1, 0.5] else null end;
def usd($p; $u): (((($u.input_tokens // 0) + ($u.cache_creation_input_tokens // 0) * 1.25
    + ($u.cache_read_input_tokens // 0) * 0.1) * $p[0]) + ($u.output_tokens // 0) * $p[1]) / 1e6;
