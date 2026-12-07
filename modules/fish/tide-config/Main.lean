def main (args : List String) : IO Unit := do
  let arg := args.head!
  let cnt ← IO.FS.readFile arg
  let prefix_ := "-------------------------------------------------------> set -U"
  let replacement := "set -U"
  let cfg := cnt.splitOn "\n"
    |> List.filter (String.startsWith · prefix_)
    |> List.map (fun line => replacement ++ (line.drop prefix_.length).toString)
    |> String.intercalate "\n"
  IO.print (cfg ++ "\n")
