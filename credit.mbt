///|
fn field(j : Json, k : String) -> Json {
  match j {
    Object(m) => m.get(k).unwrap_or(Json::null())
    _ => Json::null()
  }
}

///|
fn has(j : Json, k : String) -> Bool {
  match j {
    Object(m) => m.contains(k)
    _ => false
  }
}

///|
fn is_array(j : Json) -> Bool {
  match j {
    Array(_) => true
    _ => false
  }
}

///|
fn is_http(s : String) -> Bool {
  let u = @url.parse(s) catch { _ => return false }
  (u.scheme == Some("https") || u.scheme == Some("http")) &&
  u.host.unwrap_or("") != "" &&
  u.userinfo is None
}

///|
/// A deliberately small set of machine identifiers from Presentation 3.0.
/// Unknown extensions are retained for review, never silently approved.
fn familiar_rights(s : String) -> Bool {
  if s == "http://creativecommons.org/publicdomain/zero/1.0/" ||
    s == "http://creativecommons.org/publicdomain/mark/1.0/" {
    return true
  }
  if s.strip_prefix("http://creativecommons.org/licenses/") is Some(rest) {
    return match rest.split_once("/") {
      Some((kind, version)) =>
        kind is ("by" | "by-sa" | "by-nd" | "by-nc" | "by-nc-sa" | "by-nc-nd") &&
        version is ("4.0/" | "3.0/" | "2.5/" | "2.0/")
      None => false
    }
  }
  if s.strip_prefix("http://rightsstatements.org/vocab/") is Some(rest) {
    return match rest.split_once("/") {
      Some((code, "1.0/")) =>
        code
        is ("InC"
        | "InC-OW-EU"
        | "InC-EDU"
        | "InC-NC"
        | "InC-RUU"
        | "NoC-CR"
        | "NoC-NC"
        | "NoC-OKLR"
        | "NoC-US"
        | "CNE"
        | "UND"
        | "NKC")
      _ => false
    }
  }
  false
}

///|
fn has_text(j : Json) -> Bool {
  guard j is Object(entries) && !entries.is_empty() else { return false }
  for lang, texts in entries {
    if lang.is_blank() ||
      arr(texts).is_empty() ||
      arr(texts).any(t => str(t).is_blank()) {
      return false
    }
  }
  true
}

///|
fn positive_dimension(j : Json) -> Bool {
  match j {
    Number(n, ..) => n > 0 && n.is_finite() && n.trunc() == n
    _ => false
  }
}

///|
fn canvas_target(target : Json, cid : String) -> Bool {
  let source = match str(field(target, "type")) {
    "SpecificResource" => field(target, "source")
    _ => target
  }
  let id = match source {
    String(s) => s
    _ if str(field(source, "type")) == "Canvas" => str(field(source, "id"))
    _ => return false
  }
  id == cid ||
  (id.has_prefix(cid + "#") && id.length() > cid.length() + 1 && is_http(id))
}

///|
fn arr(j : Json) -> Array[Json] {
  match j {
    Array(a) => a
    _ => []
  }
}

///|
fn str(j : Json) -> String {
  match j {
    String(s) => s
    _ => ""
  }
}

///|
/// The core parser can switch to an iterative algorithm. Bound the depth of
/// untrusted metadata before comparing or pretty-printing retained values.
fn within_depth(j : Json, remaining : Int32) -> Bool {
  match j {
    Array(values) =>
      remaining > 0 && values.all(v => within_depth(v, remaining - 1))
    Object(entries) =>
      remaining > 0 && entries.values().all(v => within_depth(v, remaining - 1))
    _ => true
  }
}

///|
fn context_has(j : Json, version : String) -> Bool {
  match j {
    String(s) =>
      s == "http://iiif.io/api/presentation/\{version}/context.json" ||
      s == "https://iiif.io/api/presentation/\{version}/context.json"
    Array(a) => a.any(fn(x) { context_has(x, version) })
    _ => false
  }
}

///|
#derive(ToJson)
pub struct Claim {
  level : String
  path : String
  property : String
  raw : Json
}

///|
#derive(ToJson)
pub struct ImageServiceRef {
  id : String
  kind : String
  path : String
  profile : Json
  profile_path : String?
}

///|
#derive(ToJson)
pub struct Credit {
  manifest_id : String
  manifest_label : Json
  canvas_id : String
  canvas_index : Int32
  canvas_label : Json
  annotation_id : String
  body_path : String
  image_path : String
  body_resource_id : String?
  source_selector : Json
  image_id : String
  image_label : Json
  image_service_ids : Array[String]
  image_services : Array[ImageServiceRef]
  target : Json
  choice_group : String?
  claims : Array[Claim]
  rights_status : String
  image_rights_declared : Bool
}

///|
#derive(ToJson)
pub struct Proof {
  status : String
  canvases : Array[String]
  credits : Array[Credit]
  warnings : Array[String]
}

///|
fn collect_claims(
  j : Json,
  level : String,
  path : String,
  claims : Array[Claim],
) -> Unit {
  for k in ["rights", "requiredStatement", "provider", "metadata"] {
    let value = field(j, k)
    if has(j, k) {
      claims.push({ level, path: path + "/" + k, property: k, raw: value, })
    }
  }
}

///|
fn service_identity(
  svc : Json,
  path : String,
  warnings : Array[String],
) -> (String, String)? {
  for (key, legacy_key) in [("id", "@id"), ("type", "@type")] {
    if has(svc, key) &&
      has(svc, legacy_key) &&
      field(svc, key) != field(svc, legacy_key) {
      warnings.push("conflicting service aliases: " + path)
      return None
    }
  }
  let kind = str(field(svc, if has(svc, "type") { "type" } else { "@type" }))
  let id = str(field(svc, if has(svc, "id") { "id" } else { "@id" }))
  if kind.is_blank() || !is_http(id) {
    warnings.push("missing or invalid service id/type: " + path)
    return None
  }
  if kind is ("ImageService1" | "ImageService2" | "ImageService3") {
    Some((id, kind))
  } else {
    None
  }
}

///|
/// Only resolve explicit service references. Never attach all shared services
/// to every image or select a winner among ambiguous definitions.
fn shared_services(
  m : Json,
  warnings : Array[String],
) -> Map[String, (String, String, Json)] {
  let index : Map[String, (String, String, Json)] = Map([])
  let defs = field(m, "services")
  if has(m, "services") && !is_array(defs) {
    warnings.push("malformed shared services: /services")
  }
  for i, svc in arr(defs) {
    let path = "/services/\{i}"
    if service_identity(svc, path, warnings) is Some((id, kind)) {
      if index.contains(id) {
        warnings.push("ambiguous shared service id: " + path)
        index[id] = ("", path, Json::null())
      } else {
        index[id] = (kind, path, svc)
      }
    }
  }
  index
}

///|
fn image_services(
  image : Json,
  image_path : String,
  shared : Map[String, (String, String, Json)],
  claims : Array[Claim],
  warnings : Array[String],
) -> (Array[String], Array[ImageServiceRef]) {
  let ids : Array[String] = []
  let refs : Array[ImageServiceRef] = []
  let seen : Map[String, (String, Json)] = Map([])
  let services = field(image, "service")
  if has(image, "service") && (!is_array(services) || arr(services).is_empty()) {
    warnings.push("malformed service array: " + image_path + "/service")
  }
  for i, svc in arr(services) {
    let path = image_path + "/service/\{i}"
    guard service_identity(svc, path, warnings) is Some((id, kind)) else {
      continue
    }
    collect_claims(svc, "image_service", path, claims)
    let mut profile = field(svc, "profile")
    let mut profile_path = if has(svc, "profile") {
      Some(path + "/profile")
    } else {
      None
    }
    if shared.get(id) is Some((shared_kind, sp, definition)) {
      if kind != shared_kind {
        warnings.push("inconsistent shared service: " + path)
      } else {
        if !seen.contains(id) {
          collect_claims(definition, "image_service", sp, claims)
        }
        if has(definition, "profile") {
          if profile_path is None {
            profile = field(definition, "profile")
            profile_path = Some(sp + "/profile")
          } else if profile != field(definition, "profile") {
            warnings.push("conflicting profiles: " + path + " and " + sp)
          }
        }
      }
    }
    if profile_path is Some(pp) && str(profile).is_blank() {
      warnings.push("malformed service profile: " + pp)
    }
    if seen.get(id) is Some(previous) {
      if previous != (kind, profile) {
        warnings.push("inconsistent image service records: " + path)
      }
    } else {
      ids.push(id)
      seen[id] = (kind, profile)
    }
    refs.push({ id, kind, path, profile, profile_path, })
  }
  (ids, refs)
}

///|
fn review_claims(claims : Array[Claim], warnings : Array[String]) -> String {
  let mut status = "not_declared"
  for claim in claims {
    if claim.property == "rights" {
      let uri = str(claim.raw)
      if !is_http(uri) {
        warnings.push("malformed or unsupported rights URI: " + claim.path)
        status = "malformed_declaration_review_required"
      } else if !familiar_rights(uri) {
        warnings.push("unverified rights URI: " + claim.path)
        if status != "malformed_declaration_review_required" {
          status = "unverified_declaration_review_required"
        }
      } else if status == "not_declared" {
        status = "declared_review_required"
      }
    } else if claim.property == "requiredStatement" &&
      (
        !has_text(field(claim.raw, "label")) ||
        !has_text(field(claim.raw, "value"))
      ) {
      warnings.push("malformed requiredStatement: " + claim.path)
    }
  }
  status
}

///|
fn emit_credit(
  manifest : Json,
  canvas : Json,
  c : Int32,
  item : Json,
  body : Json,
  path : String,
  choice : String?,
  inherited : Array[Claim],
  shared : Map[String, (String, String, Json)],
  credits : Array[Credit],
  warnings : Array[String],
) -> Unit {
  let claims = inherited.copy()
  let (image, image_path, resource_id, selector) = if str(field(body, "type")) ==
    "SpecificResource" {
    let source = field(body, "source")
    let selection = field(body, "selector")
    let image_api = str(field(selection, "type")) == "ImageApiSelector"
    if has(body, "selector") && !image_api {
      warnings.push(
        "unsupported SpecificResource selector: " + path + "/selector",
      )
      return
    }
    // A bare service URI identifies an abstract image only in this selector pattern.
    if !(image_api && source is String(_)) &&
      str(field(source, "type")) != "Image" {
      warnings.push("missing or unsupported image source: " + path + "/source")
      return
    }
    for k in ["rotation", "region", "size", "quality", "format"] {
      if has(selection, k) && str(field(selection, k)).is_blank() {
        warnings.push(
          "expected a nonempty selector string: " + path + "/selector/" + k,
        )
      }
    }
    collect_claims(body, "specific_resource", path, claims)
    let rid = str(field(body, "id"))
    if has(body, "id") && !is_http(rid) {
      warnings.push(
        "invalid or unsupported SpecificResource id: " + path + "/id",
      )
    }
    (
      source,
      path + "/source",
      if rid == "" {
        None
      } else {
        Some(rid)
      },
      selection,
    )
  } else {
    if str(field(body, "type")) != "Image" {
      warnings.push("unsupported or missing image: " + path)
      return
    }
    (body, path, None, Json::null())
  }
  let image_id = match image {
    String(s) => s
    _ => str(field(image, "id"))
  }
  if !is_http(image_id) {
    warnings.push("invalid or missing image id: " + image_path)
    return
  }
  collect_claims(image, "image", image_path, claims)
  let (services, refs) = image_services(
    image, image_path, shared, claims, warnings,
  )
  let rights_status = review_claims(claims, warnings)
  credits.push({
    manifest_id: str(field(manifest, "id")),
    manifest_label: field(manifest, "label"),
    canvas_id: str(field(canvas, "id")),
    canvas_index: c,
    canvas_label: field(canvas, "label"),
    annotation_id: str(field(item, "id")),
    body_path: path,
    image_id,
    image_path,
    body_resource_id: resource_id,
    source_selector: selector,
    image_label: field(image, "label"),
    image_service_ids: services,
    image_services: refs,
    target: field(item, "target"),
    choice_group: choice,
    claims,
    rights_status,
    image_rights_declared: claims.any(fn(x) {
      x.property == "rights" && x.level == "image"
    }),
  })
}

///|
/// Inspect supported painting-image structures; unresolved resources remain explicit.
pub fn inspect_manifest(m : Json) -> Proof {
  let canvases : Array[String] = []
  let credits : Array[Credit] = []
  let warnings : Array[String] = []
  if !within_depth(m, 128) {
    return {
      status: "unsupported_depth",
      canvases,
      credits,
      warnings: ["Input exceeds 128 nested containers"],
    }
  }
  let ctx = field(m, "@context")
  if arr(ctx).any(v => !(v is (String(_) | Object(_)))) {
    return { status: "malformed_context", canvases, credits, warnings, }
  }
  if !context_has(ctx, "3") || context_has(ctx, "2") {
    let version = if context_has(ctx, "2") { "2" } else { "unknown" }
    return {
      status: "unsupported_version:" + version,
      canvases,
      credits,
      warnings,
    }
  }
  if is_array(ctx) {
    let contexts = arr(ctx)
    if !context_has(contexts[contexts.length() - 1], "3") ||
      contexts.filter(fn(x) { context_has(x, "3") }).length() != 1 {
      return { status: "malformed_context", canvases, credits, warnings, }
    }
  }
  if str(field(m, "type")) != "Manifest" {
    return { status: "unsupported_resource_type", canvases, credits, warnings, }
  }
  if !is_http(str(field(m, "id"))) ||
    arr(field(m, "items")).is_empty() ||
    has(m, "@graph") {
    warnings.push("missing/invalid manifest id, items, or forbidden @graph")
    return { status: "malformed_manifest", canvases, credits, warnings, }
  }
  if !has_text(field(m, "label")) {
    warnings.push("missing or malformed manifest label: /label")
  }
  let shared = shared_services(m, warnings)
  let visited : Map[String, Bool] = Map([])
  let root_claims : Array[Claim] = []
  collect_claims(m, "manifest", "", root_claims)
  for ci, canvas in arr(field(m, "items")) {
    let cp = "/items/\{ci}"
    let cid = str(field(canvas, "id"))
    if str(field(canvas, "type")) != "Canvas" || !is_http(cid) {
      warnings.push("unsupported canvas: " + cp)
      continue
    }
    if visited.contains(cid) {
      warnings.push("duplicate canvas id: " + cp)
      continue
    }
    visited[cid] = true
    canvases.push(cid)
    if !positive_dimension(field(canvas, "width")) ||
      !positive_dimension(field(canvas, "height")) {
      warnings.push("missing or invalid spatial extent for image canvas: " + cp)
    }
    if arr(field(canvas, "items")).is_empty() {
      warnings.push("missing or unsupported canvas items: " + cp)
      continue
    }
    let canvas_claims = root_claims.copy()
    collect_claims(canvas, "canvas", cp, canvas_claims)
    for pi, page in arr(field(canvas, "items")) {
      let pp = cp + "/items/\{pi}"
      if str(field(page, "type")) != "AnnotationPage" ||
        arr(field(page, "items")).is_empty() {
        warnings.push("unresolved or malformed annotation page: " + pp)
        continue
      }
      if !is_http(str(field(page, "id"))) {
        warnings.push("missing or invalid annotation page id: " + pp + "/id")
      }
      let page_claims = canvas_claims.copy()
      collect_claims(page, "annotation_page", pp, page_claims)
      for ai, item in arr(field(page, "items")) {
        let ap = pp + "/items/\{ai}"
        let motivation = field(item, "motivation")
        if str(motivation) != "painting" &&
          !arr(motivation).any(x => str(x) == "painting") {
          warnings.push(
            "missing or non-painting motivation in canvas items: " +
            ap +
            "/motivation",
          )
          continue
        }
        if str(field(item, "type")) != "Annotation" ||
          !is_http(str(field(item, "id"))) {
          warnings.push("invalid painting annotation: " + ap)
          continue
        }
        let target = field(item, "target")
        if !canvas_target(target, cid) {
          warnings.push(
            "unsupported or mismatched painting target: " + ap + "/target",
          )
          continue
        }
        let item_claims = page_claims.copy()
        collect_claims(item, "annotation", ap, item_claims)
        collect_claims(target, "target", ap + "/target", item_claims)
        collect_claims(
          field(target, "source"),
          "target_source",
          ap + "/target/source",
          item_claims,
        )
        let body = field(item, "body")
        let bp = ap + "/body"
        if str(field(body, "type")) == "Choice" {
          collect_claims(body, "choice", bp, item_claims)
          if !is_array(field(body, "items")) ||
            arr(field(body, "items")).length() == 0 {
            warnings.push("missing choice alternatives: " + bp)
          }
          for bi, alternative in arr(field(body, "items")) {
            emit_credit(
              m,
              canvas,
              ci,
              item,
              alternative,
              bp + "/items/\{bi}",
              Some(bp),
              item_claims,
              shared,
              credits,
              warnings,
            )
          }
        } else {
          emit_credit(
            m,
            canvas,
            ci,
            item,
            body,
            bp,
            None,
            item_claims,
            shared,
            credits,
            warnings,
          )
        }
      }
    }
  }
  if credits.length() == 0 {
    warnings.push("no supported painting images")
  }
  {
    status: if warnings.length() == 0 {
      "inspected"
    } else {
      "partial_review_required"
    },
    canvases,
    credits,
    warnings,
  }
}

///|
/// Parse strict JSON text first. Never pick the last duplicate property silently.
pub fn inspect_json(source : String) -> Proof {
  inspect_manifest(
    @json.parse(source, reject_duplicate_keys=true, preserve_number_repr=true),
  ) catch {
    _ =>
      {
        status: "invalid_json",
        canvases: [],
        credits: [],
        warnings: [
          "JSON parse rejected (syntax, Unicode escape, or duplicate key)",
        ],
      }
  }
}

///|
/// Serialize a report from strict JSON input. Raw strings may contain untrusted metadata.
pub fn inspect_json_report(source : String) -> String {
  @json.ToJson::to_json(inspect_json(source)).stringify(indent=2)
}
