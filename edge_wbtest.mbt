///|
fn base(body : String, target : String, extra : String) -> String {
  sample(body, target~, root=extra)
}

///|
test "duplicate JSON properties and malformed syntax rejected" {
  assert_eq(
    inspect_json(
      "{\"rights\":null,\"rights\":\"http://creativecommons.org/licenses/by/4.0/\"}",
    ).status,
    "invalid_json",
  )
  assert_eq(inspect_json("{").status, "invalid_json")
}

///|
test "manifest missing id and items rejected" {
  let r = inspect_json(
    "{\"@context\":\"http://iiif.io/api/presentation/3/context.json\",\"type\":\"Manifest\"}",
  )
  assert_eq(r.status, "malformed_manifest")
  assert_eq(r.credits.length(), 0)
}

///|
test "misordered v3 context rejected" {
  let r = inspect_json(
    "{\"@context\":[\"http://iiif.io/api/presentation/3/context.json\",\"https://example.invalid/extension\"],\"type\":\"Manifest\"}",
  )
  assert_eq(r.status, "malformed_context")
}

///|
test "malformed rights remains visible and not treated as absence" {
  let r = inspect_json(
    base(
      "{\"type\":\"Image\",\"id\":\"https://example.invalid/i\",\"rights\":null}",
      "\"https://example.invalid/c\"", "",
    ),
  )
  assert_eq(r.status, "partial_review_required")
  assert_eq(r.credits[0].rights_status, "malformed_declaration_review_required")
  assert_eq(r.credits[0].claims[0].raw, Json::null())
  assert_true(r.credits[0].image_rights_declared)
}

///|
test "conflicting service aliases never selected" {
  let r = inspect_json(
    base(
      "{\"type\":\"Image\",\"id\":\"https://example.invalid/i\",\"service\":[{\"type\":\"ImageService3\",\"id\":\"https://example.invalid/s1\",\"@id\":\"https://example.invalid/s2\"}]}",
      "\"https://example.invalid/c\"", "",
    ),
  )
  assert_eq(r.status, "partial_review_required")
  assert_eq(r.credits[0].image_service_ids.length(), 0)
}

///|
test "mismatched target does not become credit for canvas" {
  let r = inspect_json(
    base(
      "{\"type\":\"Image\",\"id\":\"https://example.invalid/i\"}", "\"https://example.invalid/other\"",
      "",
    ),
  )
  assert_eq(r.status, "partial_review_required")
  assert_eq(r.credits.length(), 0)
}

///|
test "reference-only page explicit unresolved" {
  let r = inspect_json(
    "{\"@context\":\"http://iiif.io/api/presentation/3/context.json\",\"id\":\"https://example.invalid/m\",\"type\":\"Manifest\",\"items\":[{\"type\":\"Canvas\",\"id\":\"https://example.invalid/c\",\"items\":[{\"type\":\"AnnotationPage\",\"id\":\"https://example.invalid/page\"}]}]}",
  )
  assert_eq(r.status, "partial_review_required")
  assert_eq(r.credits.length(), 0)
}

///|
test "known service alias deduplication and auth ignored" {
  let r = inspect_json(
    base(
      "{\"type\":\"Image\",\"id\":\"https://example.invalid/i\",\"service\":[{\"@type\":\"ImageService2\",\"@id\":\"https://example.invalid/s\"},{\"type\":\"ImageService2\",\"id\":\"https://example.invalid/s\"},{\"@type\":\"AuthCookieService1\",\"@id\":\"https://example.invalid/auth\"}]}",
      "\"https://example.invalid/c\"", "\"rights\":\"http://creativecommons.org/licenses/by/4.0/\",",
    ),
  )
  assert_eq(r.status, "inspected")
  assert_eq(r.credits[0].image_service_ids, ["https://example.invalid/s"])
  assert_false(r.credits[0].image_rights_declared)
  assert_eq(r.credits[0].rights_status, "declared_review_required")
}
