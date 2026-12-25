///|
#cfg(target="js")
let prefix = 2

///|
#cfg(not(target="js"))
let prefix = 1

///|
/// A fixed example. The native cmd/report handles local input.
fn main {
  if @env.args().length() > prefix {
    println(
      "Use moon run --target native cmd/report -- FILE to read a manifest.",
    )
    @env.exit(2)
  }
  let sample =
    #|{
    #|  "@context": "http://iiif.io/api/presentation/3/context.json",
    #|  "id": "https://example.invalid/manifest",
    #|  "type": "Manifest",
    #|  "label": {
    #|    "en": [
    #|      "Example"
    #|    ]
    #|  },
    #|  "rights": "http://creativecommons.org/licenses/by/4.0/",
    #|  "requiredStatement": {
    #|    "label": {
    #|      "en": [
    #|        "Credit"
    #|      ]
    #|    },
    #|    "value": {
    #|      "en": [
    #|        "<p>Source <b>untrusted</b></p>"
    #|      ]
    #|    }
    #|  },
    #|  "items": [
    #|    {
    #|      "id": "https://example.invalid/canvas-2",
    #|      "type": "Canvas",
    #|      "items": [
    #|        {
    #|          "type": "AnnotationPage",
    #|          "items": [
    #|            {
    #|              "id": "https://example.invalid/annotation-2",
    #|              "type": "Annotation",
    #|              "motivation": "painting",
    #|              "body": {
    #|                "type": "Image",
    #|                "id": "https://example.invalid/image-2.jpg",
    #|                "rights": "http://rightsstatements.org/vocab/InC/1.0/",
    #|                "requiredStatement": {
    #|                  "label": {
    #|                    "en": [
    #|                      "Credit"
    #|                    ]
    #|                  },
    #|                  "value": {
    #|                    "en": [
    #|                      "Image credit"
    #|                    ]
    #|                  }
    #|                }
    #|              },
    #|              "target": "https://example.invalid/canvas-2"
    #|            }
    #|          ],
    #|          "id": "https://example.invalid/page-2"
    #|        }
    #|      ],
    #|      "rights": "http://rightsstatements.org/vocab/InC/1.0/",
    #|      "width": 100,
    #|      "height": 100
    #|    },
    #|    {
    #|      "id": "https://example.invalid/canvas-1",
    #|      "type": "Canvas",
    #|      "items": [
    #|        {
    #|          "type": "AnnotationPage",
    #|          "items": [
    #|            {
    #|              "id": "https://example.invalid/annotation-1",
    #|              "type": "Annotation",
    #|              "motivation": "painting",
    #|              "body": {
    #|                "type": "Image",
    #|                "id": "https://example.invalid/image-1.jpg"
    #|              },
    #|              "target": "https://example.invalid/canvas-1"
    #|            }
    #|          ],
    #|          "id": "https://example.invalid/page-1"
    #|        }
    #|      ],
    #|      "width": 100,
    #|      "height": 100
    #|    }
    #|  ]
    #|}
  let proof = @credit_proof.inspect_json(sample)
  guard proof.status == "inspected" && proof.credits.length() > 0 else {
    @env.exit(1)
  }
  println(@json.ToJson::to_json(proof.credits[0]).stringify(indent=2))
}
