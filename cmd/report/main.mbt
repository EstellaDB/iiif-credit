///|
async fn main {
  let usage = "Usage: report [FILE | -]\nNo argument reads fixtures/example.json. Use - for stdin."
  let path = match @env.args()[1:] {
    [] => "fixtures/example.json"
    ["--help"] | ["-h"] => {
      println(usage)
      return
    }
    [name] => name
    _ => {
      @stdio.stderr.text.write(usage + "\n")
      @env.exit(2)
    }
  }
  let data = try {
    if path == "-" {
      @stdio.stdin.read_all()
    } else {
      @fs.read_binary(path)
    }
  } catch {
    _ => {
      @stdio.stderr.text.write("Cannot read local input.\n")
      @env.exit(2)
    }
  }
  let source = @utf8.decode(data) catch {
    _ => {
      @stdio.stderr.text.write("Input must be UTF-8.\n")
      @env.exit(2)
    }
  }
  let report = @credit_proof.inspect_json(source)
  @stdio.stdout.text.write(
    @json.ToJson::to_json(report).stringify(indent=2) + "\n",
  )
  if report.status != "inspected" {
    @env.exit(1)
  }
}
