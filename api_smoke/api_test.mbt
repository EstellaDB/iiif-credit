///|
test "external caller gets typed report and JSON serialization" {
  let report = @iiif_credit.inspect_json("{")
  assert_eq(report.status, "invalid_json")
  assert_eq(report.credits.length(), 0)
  let serialized = @iiif_credit.inspect_json_report("{")
  assert_true(serialized.contains("invalid_json"))
}

///|
test "external caller reads image and source claims by scope" {
  let input =
    #|{"@context":"http://iiif.io/api/presentation/3/context.json","type":"Manifest","id":"https://example.invalid/m","label":{"en":["A"]},"rights":"http://creativecommons.org/licenses/by/4.0/",
    #|"items":[{"type":"Canvas","id":"https://example.invalid/c","width":120,"height":60,"items":[{"type":"AnnotationPage","id":"https://example.invalid/p",
    #|"items":[{"type":"Annotation","id":"https://example.invalid/a","motivation":"painting","body":{"type":"Image","id":"https://example.invalid/i"},"target":"https://example.invalid/c"}]}]}]}
  let proof = @iiif_credit.inspect_json(input)
  assert_eq(proof.status, "inspected")
  let c = proof.credits[0]
  assert_eq(c.image_id, "https://example.invalid/i")
  assert_eq(c.claims[0].level, "manifest")
  assert_false(c.image_rights_declared)
}
