///|
fn sample(
  body : String,
  target~ : String = "\"https://example.invalid/c\"",
  root~ : String = "",
  motivation~ : String = "\"painting\"",
) -> String {
  let result =
    $|{"@context":"http://iiif.io/api/presentation/3/context.json",
    $|"type":"Manifest","id":"https://example.invalid/m","label":{"none":["M"]},\{root}
    $|"items":[{"type":"Canvas","id":"https://example.invalid/c","width":100,"height":100,
    $|"items":[{"type":"AnnotationPage","id":"https://example.invalid/p","items":[
    $|{"type":"Annotation","id":"https://example.invalid/a","motivation":\{motivation},
    $|"target":\{target},"body":\{body}}]}]}]}
  result
}

///|
let direct = "{\"type\":\"Image\",\"id\":\"https://example.invalid/i\"}"

///|
test "registry string source does not invent a download or service" {
  let body =
    #|{"type":"SpecificResource","source":"https://example.invalid/iiif/i","selector":{"type":"ImageApiSelector","rotation":"!90"}}
  let r = inspect_json(sample(body))
  assert_eq(r.status, "inspected")
  let c = r.credits[0]
  assert_eq(c.image_id, "https://example.invalid/iiif/i")
  assert_eq(c.image_path, c.body_path + "/source")
  assert_eq(c.image_services.length(), 0)
  assert_eq(str(field(c.source_selector, "rotation")), "!90")
}

///|
test "preserve invalid selection values while requesting review" {
  let body =
    #|{"type":"SpecificResource","source":{"type":"Image","id":"https://example.invalid/i"},"selector":{"type":"ImageApiSelector","rotation":90,"region":null}}
  let r = inspect_json(sample(body))
  assert_eq(r.status, "partial_review_required")
  assert_eq(field(r.credits[0].source_selector, "rotation"), Json::number(90))
  assert_true(r.warnings.any(w => w.contains("/selector/rotation")))
  assert_true(r.warnings.any(w => w.contains("/selector/region")))
}

///|
test "canvas specific target and source selector stay separate" {
  let target =
    #|{"type":"SpecificResource","source":{"type":"Canvas","id":"https://example.invalid/c"},"selector":{"type":"FragmentSelector","value":"xywh=1,2,3,4"}}
  let r = inspect_json(sample(direct, target~))
  assert_eq(r.status, "inspected")
  assert_eq(r.credits[0].target, try! @json.parse(target))
  assert_eq(r.credits[0].source_selector, Json::null())
  let other = target.replace(old="/c\"", new="/other\"")
  assert_eq(inspect_json(sample(direct, target=other)).credits.length(), 0)
}

///|
test "additional motivations must not hide a painting" {
  let r = inspect_json(sample(direct, motivation="[\"other\",\"painting\"]"))
  assert_eq(r.credits.length(), 1)
}

///|
test "missing motivation alongside a good painting is visible" {
  let input = sample(direct).replace(
    old="\"items\":[\n{\"type\":\"Annotation\"",
    new="\"items\":[{}, {\"type\":\"Annotation\"",
  )
  assert_true(input.contains("[{},"))
  let r = inspect_json(input)
  assert_eq(r.credits.length(), 1)
  assert_eq(r.status, "partial_review_required")
}

///|
test "check required structures without discarding recoverable credits" {
  for
    lost in [
      "\"label\":{\"none\":[\"M\"]},", "\"id\":\"https://example.invalid/p\",", "\"width\":100,",
    ] {
    let r = inspect_json(sample(direct).replace(old=lost, new=""))
    assert_eq(r.credits.length(), 1)
    assert_eq(r.status, "partial_review_required")
  }
}

///|
test "unknown rights remain evidence only" {
  let r = inspect_json(
    sample(
      direct,
      root="\"rights\":\"https://creativecommons.org.example.invalid/licenses/by/4.0/\",",
    ),
  )
  assert_eq(r.status, "partial_review_required")
  assert_eq(
    r.credits[0].rights_status,
    "unverified_declaration_review_required",
  )
  assert_false(r.credits[0].image_rights_declared)
  assert_eq(r.credits[0].claims[0].path, "/rights")
}

///|
test "a scheme without a host is not a rights declaration URI" {
  let r = inspect_json(
    sample(direct, root="\"rights\":\"https:///missing-host\","),
  )
  assert_eq(r.credits[0].rights_status, "malformed_declaration_review_required")
}

///|
test "language maps need usable arrays of text" {
  for
    bad in [
      "{}", "{\"none\":[]}", "{\"en\":\"text\"}", "{\"none\":[false]}", "{\"none\":[\"  \"]}",
    ] {
    let r = inspect_json(
      sample(
        direct,
        root="\"requiredStatement\":{\"label\":{\"none\":[\"Credit\"]},\"value\":" +
          bad +
          "},",
      ),
    )
    assert_eq(r.status, "partial_review_required")
    assert_eq(field(r.credits[0].claims[0].raw, "value"), try! @json.parse(bad))
  }
}

///|
test "shared service details stay linked to the referenced service" {
  let body =
    #|{"type":"Image","id":"https://example.invalid/i","service":[{"id":"https://example.invalid/s","type":"ImageService3"}]}
  let root =
    #|"services":[{"id":"https://example.invalid/s","type":"ImageService3","profile":"level2","requiredStatement":{"label":{"en":["Credit"]},"value":{"none":["Notice"]}}}],
  let r = inspect_json(sample(body, root~))
  assert_eq(r.status, "inspected")
  assert_eq(str(r.credits[0].image_services[0].profile), "level2")
  assert_eq(
    r.credits[0].image_services[0].profile_path,
    Some("/services/0/profile"),
  )
  assert_eq(r.credits[0].claims[0].path, "/services/0/requiredStatement")
}

///|
test "same service id does not erase conflicting profiles" {
  let body =
    #|{"type":"Image","id":"https://example.invalid/i","service":[{"id":"https://example.invalid/s","type":"ImageService3","profile":"level1"},{"id":"https://example.invalid/s","type":"ImageService3","profile":"level2"}]}
  let r = inspect_json(sample(body))
  assert_eq(r.status, "partial_review_required")
  assert_eq(r.credits[0].image_service_ids.length(), 1)
  assert_eq(r.credits[0].image_services.length(), 2)
}

///|
test "large numerical evidence round trips through strict API" {
  let text = inspect_json_report(
    sample(
      direct,
      root="\"metadata\":[{\"key\":9007199254740993,\"decimal\":1.00e+0}],",
    ),
  )
  assert_true(text.contains("9007199254740993"))
  assert_true(text.contains("1.00e+0"))
}

///|
test "service profile provenance and malformed service declarations" {
  let body =
    #|{"type":"Image","id":"https://example.invalid/i","service":[{"id":"https://example.invalid/s","type":"ImageService3","profile":"level1","rights":"http://rightsstatements.org/vocab/NKC/1.0/"}]}
  let def =
    #|{"@id":"https://example.invalid/s","@type":"ImageService3","profile":"level2"}
  let r = inspect_json(sample(body, root="\"services\":[" + def + "],"))
  assert_eq(r.status, "partial_review_required")
  let c = r.credits[0]
  assert_true(r.warnings.any(w => w.contains("conflicting profiles")))
  assert_eq(
    c.image_services[0].profile_path,
    Some(c.image_path + "/service/0/profile"),
  )
  assert_eq(c.claims[0].level, "image_service")
  assert_false(c.image_rights_declared)
  for bad in ["null", "[" + def + "," + def + "]"] {
    let proof = inspect_json(sample(body, root="\"services\":" + bad + ","))
    assert_eq(proof.status, "partial_review_required")
    assert_eq(str(proof.credits[0].image_services[0].profile), "level1")
  }
  let wrong = inspect_json(sample(body.replace(old="\"level1\"", new="[]")))
  assert_eq(wrong.status, "partial_review_required")
  assert_true(is_array(wrong.credits[0].image_services[0].profile))
}

///|
test "rights families and extension links remain distinct" {
  for
    uri in [
      "http://creativecommons.org/publicdomain/zero/1.0/", "http://rightsstatements.org/vocab/NoC-US/1.0/",
      "http://creativecommons.org/licenses/by-nc-nd/4.0/",
    ] {
    let r = inspect_json(sample(direct, root="\"rights\":\"" + uri + "\","))
    assert_eq(r.credits[0].rights_status, "declared_review_required")
    assert_false(r.credits[0].image_rights_declared)
  }
  for
    uri in [
      "http://creativecommons.org/licenses/by", "http://creativecommons.org/licenses/unknown/4.0/",
      "http://rightsstatements.org/vocab/InC/", "https://creativecommons.org/licenses/by/4.0/",
    ] {
    let r = inspect_json(sample(direct, root="\"rights\":\"" + uri + "\","))
    assert_eq(
      r.credits[0].rights_status,
      "unverified_declaration_review_required",
    )
    assert_eq(str(r.credits[0].claims[0].raw), uri)
  }
}

///|
test "no invented image from untyped bare body or missing source" {
  for
    body in [
      "\"https://example.invalid/i\"", "{\"type\":\"SpecificResource\",\"selector\":{\"type\":\"ImageApiSelector\"}}",
      "{\"type\":\"Image\",\"id\":\"https://user@example.invalid/i\"}",
    ] {
    assert_eq(inspect_json(sample(body)).credits.length(), 0)
  }
  for
    target in [
      "null", "{\"type\":\"Image\",\"id\":\"https://example.invalid/c\"}", "\"https://example.invalid/c#\"",
    ] {
    assert_eq(inspect_json(sample(direct, target~)).credits.length(), 0)
  }
}

///|
test "specific resource with typed source and no selector is not necessarily a crop" {
  let body =
    #|{"type":"SpecificResource","id":null,"source":{"type":"Image","id":"https://example.invalid/i"}}
  let r = inspect_json(sample(body))
  assert_eq(r.status, "partial_review_required")
  assert_eq(r.credits[0].source_selector, Json::null())
  assert_true(r.warnings.any(w => w.contains("/body/id")))
  let ok = inspect_json(sample(body.replace(old="\"id\":null,", new="")))
  assert_eq(ok.status, "inspected")
}

///|
test "hostile markup and multiple languages survive as data" {
  let root =
    #|"requiredStatement":{"label":{"zh-Hans":["署名"]},"value":{"en":["<script>example()</script>"],"none":["🎨"]}},
  let r = inspect_json(sample(direct, root~))
  assert_eq(r.status, "inspected")
  let values = field(r.credits[0].claims[0].raw, "value")
  assert_eq(str(arr(field(values, "en"))[0]), "<script>example()</script>")
  assert_eq(str(arr(field(values, "none"))[0]), "🎨")
}

///|
test "strict text rejects escaped duplicate keys and excessive nesting" {
  let duplicate =
    #|{"rights":null,"r\u0069ghts":"http://creativecommons.org/licenses/by/4.0/"}
  assert_eq(inspect_json(duplicate).status, "invalid_json")
  assert_eq(
    inspect_json("[".repeat(160) + "]".repeat(160)).status,
    "unsupported_depth",
  )
}
