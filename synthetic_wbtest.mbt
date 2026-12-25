///|
test "plain image no attribution never implies public domain" {
  let r = inspect_json(
    base(
      "{\"type\":\"Image\",\"id\":\"https://example.invalid/i\"}", "\"https://example.invalid/c\"",
      "",
    ),
  )
  assert_eq(r.status, "inspected")
  assert_eq(r.credits[0].rights_status, "not_declared")
  assert_false(r.credits[0].image_rights_declared)
}

///|
test "explicit source selector with separate underlying image path" {
  let r = inspect_json(
    base(
      "{\"id\":\"https://example.invalid/region\",\"type\":\"SpecificResource\",\"rights\":\"http://creativecommons.org/licenses/by/4.0/\",\"selector\":{\"type\":\"ImageApiSelector\",\"region\":\"11,22,33,44\"},\"source\":{\"type\":\"Image\",\"id\":\"https://example.invalid/i\",\"rights\":\"http://rightsstatements.org/vocab/InC/1.0/\",\"service\":[{\"id\":\"https://example.invalid/s\",\"type\":\"ImageService3\"}]}}",
      "\"https://example.invalid/c\"", "",
    ),
  )
  let c = r.credits[0]
  assert_eq(r.status, "inspected")
  assert_eq(c.body_resource_id, Some("https://example.invalid/region"))
  assert_eq(c.image_id, "https://example.invalid/i")
  assert_eq(c.image_path, "/items/0/items/0/items/0/body/source")
  assert_eq(c.image_services[0].path, c.image_path + "/service/0")
  assert_eq(str(field(c.source_selector, "region")), "11,22,33,44")
  assert_eq(c.claims[0].level, "specific_resource")
  assert_eq(c.claims[1].level, "image")
  assert_true(c.image_rights_declared)
}

///|
test "unsupported selector not guessed" {
  let r = inspect_json(
    base(
      "{\"type\":\"SpecificResource\",\"selector\":{\"type\":\"CustomSelector\"},\"source\":{\"type\":\"Image\",\"id\":\"https://example.invalid/i\"}}",
      "\"https://example.invalid/c\"", "",
    ),
  )
  assert_eq(r.status, "partial_review_required")
  assert_eq(r.credits.length(), 0)
}

///|
test "choice alternatives not independent layers" {
  let r = inspect_json(
    base(
      "{\"type\":\"Choice\",\"items\":[{\"type\":\"Image\",\"id\":\"https://example.invalid/i1\"},{\"type\":\"Image\",\"id\":\"https://example.invalid/i2\"}]}",
      "\"https://example.invalid/c\"", "",
    ),
  )
  assert_eq(r.credits.length(), 2)
  assert_eq(r.credits[0].choice_group, r.credits[1].choice_group)
  assert_eq(r.credits[0].choice_group, Some("/items/0/items/0/items/0/body"))
}

///|
test "canvas region remains raw target" {
  let r = inspect_json(
    base(
      "{\"type\":\"Image\",\"id\":\"https://example.invalid/i\"}", "\"https://example.invalid/c#xywh=1,2,3,4\"",
      "",
    ),
  )
  assert_eq(r.status, "inspected")
  assert_eq(str(r.credits[0].target), "https://example.invalid/c#xywh=1,2,3,4")
  assert_eq(r.credits[0].source_selector, Json::null())
}

///|
test "v2 unsupported even when it has canvases" {
  let r = inspect_json(
    "{\"@context\":\"http://iiif.io/api/presentation/2/context.json\",\"@id\":\"https://example.invalid/m\",\"@type\":\"sc:Manifest\",\"sequences\":[{\"canvases\":[{}]}]}",
  )
  assert_eq(r.status, "unsupported_version:2")
}

///|
test "raw upstream metadata kept as data, not image clearance" {
  let r = inspect_json(
    base(
      "{\"type\":\"Image\",\"id\":\"https://example.invalid/i\"}", "\"https://example.invalid/c\"",
      "\"metadata\":[{\"label\":{\"en\":[\"Usage\"]},\"value\":{\"en\":[\"Only test data\"]}}],\"requiredStatement\":{\"label\":{\"en\":[\"Notice\"]},\"value\":{\"en\":[\"<b>Untrusted</b>\"]}},",
    ),
  )
  assert_eq(r.status, "inspected")
  let c = r.credits[0]
  assert_eq(c.rights_status, "not_declared")
  assert_eq(c.claims[0].path, "/requiredStatement")
  assert_eq(c.claims[1].path, "/metadata")
  assert_false(c.image_rights_declared)
}

///|
test "empty and unknown context or unsupported resource" {
  assert_eq(inspect_json("null").status, "unsupported_version:unknown")
  assert_eq(
    inspect_json("{\"@context\":{\"x\":\"example\"}}").status,
    "unsupported_version:unknown",
  )
  assert_eq(
    inspect_json(
      "{\"@context\":[\"http://iiif.io/api/presentation/3/context.json\",\"http://iiif.io/api/presentation/3/context.json\"]}",
    ).status,
    "malformed_context",
  )
  assert_eq(
    inspect_json(
      "{\"@context\":\"http://iiif.io/api/presentation/3/context.json\",\"type\":\"Collection\"}",
    ).status,
    "unsupported_resource_type",
  )
}

///|
test "bad image and malformed required statement remain reviewable" {
  let no_image = inspect_json(
    base(
      "{\"type\":\"Sound\",\"id\":\"https://example.invalid/s\"}", "\"https://example.invalid/c\"",
      "",
    ),
  )
  assert_eq(no_image.status, "partial_review_required")
  assert_eq(no_image.credits.length(), 0)
  let bad = inspect_json(
    base(
      "{\"type\":\"Image\",\"id\":\"https://example.invalid/i\",\"requiredStatement\":null}",
      "\"https://example.invalid/c\"", "",
    ),
  )
  assert_eq(bad.status, "partial_review_required")
  assert_eq(bad.credits[0].claims[0].raw, Json::null())
}

///|
test "malformed service containers invalid ids and missing type" {
  let malformed = inspect_json(
    base(
      "{\"type\":\"Image\",\"id\":\"https://example.invalid/i\",\"service\":null}",
      "\"https://example.invalid/c\"", "",
    ),
  )
  assert_eq(malformed.status, "partial_review_required")
  let mixed = inspect_json(
    base(
      "{\"type\":\"Image\",\"id\":\"https://example.invalid/i\",\"service\":[null,{\"type\":\"ImageService1\",\"id\":\"not-url\"},{\"@type\":\"ImageService1\",\"@id\":\"https://example.invalid/valid\"}]}",
      "\"https://example.invalid/c\"", "",
    ),
  )
  assert_eq(mixed.status, "partial_review_required")
  assert_eq(mixed.credits[0].image_service_ids, [
    "https://example.invalid/valid",
  ])
}

///|
test "wrapper without own id still keeps explicit source path" {
  let r = inspect_json(
    base(
      "{\"type\":\"SpecificResource\",\"selector\":{\"type\":\"ImageApiSelector\",\"rotation\":\"90\"},\"source\":{\"type\":\"Image\",\"id\":\"https://example.invalid/i\"}}",
      "\"https://example.invalid/c\"", "",
    ),
  )
  assert_eq(r.status, "inspected")
  assert_eq(r.credits[0].body_resource_id, None)
}

///|
test "choice with missing alternatives not silently empty" {
  let r = inspect_json(
    base(
      "{\"type\":\"Choice\",\"items\":[]}", "\"https://example.invalid/c\"", "",
    ),
  )
  assert_eq(r.status, "partial_review_required")
  assert_eq(r.credits.length(), 0)
}

///|
test "invalid duplicate and absent painting canvas records" {
  let r = inspect_json(
    "{\"@context\":\"http://iiif.io/api/presentation/3/context.json\",\"type\":\"Manifest\",\"label\":{\"none\":[\"Example\"]},\"id\":\"https://example.invalid/m\",\"items\":[null,{\"type\":\"Canvas\",\"width\":100,\"height\":100,\"id\":\"https://example.invalid/c\"},{\"type\":\"Canvas\",\"width\":100,\"height\":100,\"id\":\"https://example.invalid/c\"}]}",
  )
  assert_eq(r.status, "partial_review_required")
  assert_eq(r.canvases, ["https://example.invalid/c"])
  assert_eq(r.credits.length(), 0)
  assert_eq(r.warnings.length(), 4)
}

///|
test "commentary annotation ignored and invalid painting warned" {
  let r = inspect_json(
    "{\"@context\":\"http://iiif.io/api/presentation/3/context.json\",\"type\":\"Manifest\",\"label\":{\"none\":[\"Example\"]},\"id\":\"https://example.invalid/m\",\"items\":[{\"type\":\"Canvas\",\"width\":100,\"height\":100,\"id\":\"https://example.invalid/c\",\"items\":[{\"type\":\"AnnotationPage\",\"id\":\"https://example.invalid/page\",\"items\":[{\"motivation\":\"commenting\"},{\"motivation\":\"painting\",\"type\":\"Annotation\"}]}]}]}",
  )
  assert_eq(r.status, "partial_review_required")
  assert_eq(r.credits.length(), 0)
  assert_eq(r.warnings.length(), 3)
  assert_true(r.warnings.any(w => w.contains("/motivation")))
}

///|
test "bare scheme and nested context reject" {
  assert_eq(
    inspect_json(
      "{\"@context\":\"http://iiif.io/api/presentation/3/context.json\",\"id\":\"https://\",\"type\":\"Manifest\",\"items\":[]}",
    ).status,
    "malformed_manifest",
  )
  assert_eq(
    inspect_json(
      "{\"@context\":[[\"http://iiif.io/api/presentation/3/context.json\"]],\"type\":\"Manifest\"}",
    ).status,
    "malformed_context",
  )
}

///|
test "source order plus independent composition layer" {
  let r = inspect_json(
    "{\"@context\":\"http://iiif.io/api/presentation/3/context.json\",\"id\":\"https://example.invalid/manifest\",\"type\":\"Manifest\",\"label\":{\"en\":[\"Example\"]},\"rights\":\"http://creativecommons.org/licenses/by/4.0/\",\"requiredStatement\":{\"label\":{\"en\":[\"Credit\"]},\"value\":{\"en\":[\"<p>Source <b>untrusted</b></p>\"]}},\"items\":[{\"id\":\"https://example.invalid/canvas-2\",\"type\":\"Canvas\",\"items\":[{\"type\":\"AnnotationPage\",\"items\":[{\"id\":\"https://example.invalid/annotation-2\",\"type\":\"Annotation\",\"motivation\":\"painting\",\"body\":{\"type\":\"Image\",\"id\":\"https://example.invalid/image-2.jpg\",\"rights\":\"http://rightsstatements.org/vocab/InC/1.0/\",\"requiredStatement\":{\"label\":{\"en\":[\"Credit\"]},\"value\":{\"en\":[\"Image credit\"]}}},\"target\":\"https://example.invalid/canvas-2\"},{\"id\":\"https://example.invalid/overlay-ann\",\"type\":\"Annotation\",\"motivation\":\"painting\",\"target\":\"https://example.invalid/canvas-2#xywh=2,3,4,5\",\"body\":{\"id\":\"https://example.invalid/overlay.jpg\",\"type\":\"Image\"}}],\"id\":\"https://example.invalid/page-2\"}],\"rights\":\"http://rightsstatements.org/vocab/InC/1.0/\",\"width\":100,\"height\":100},{\"id\":\"https://example.invalid/canvas-1\",\"type\":\"Canvas\",\"items\":[{\"type\":\"AnnotationPage\",\"items\":[{\"id\":\"https://example.invalid/annotation-1\",\"type\":\"Annotation\",\"motivation\":\"painting\",\"body\":{\"type\":\"Image\",\"id\":\"https://example.invalid/image-1.jpg\"},\"target\":\"https://example.invalid/canvas-1\"}],\"id\":\"https://example.invalid/page-1\"}],\"width\":100,\"height\":100}]}",
  )
  assert_eq(r.status, "inspected")
  assert_eq(r.canvases, [
    "https://example.invalid/canvas-2", "https://example.invalid/canvas-1",
  ])
  assert_eq(r.credits.length(), 3)
  assert_eq(r.credits[0].canvas_index, 0)
  assert_eq(r.credits[1].canvas_index, 0)
  assert_eq(r.credits[2].canvas_index, 1)
  assert_eq(r.credits[0].choice_group, None)
  assert_eq(r.credits[1].choice_group, None)
  assert_eq(
    str(r.credits[1].target),
    "https://example.invalid/canvas-2#xywh=2,3,4,5",
  )
}

///|
test "property presence distinguishes explicit null from absence" {
  assert_false(has(Json::null(), "rights"))
  let object = try! @json.parse("{\"rights\":null}")
  assert_true(has(object, "rights"))
  assert_false(has(object, "provider"))
}
