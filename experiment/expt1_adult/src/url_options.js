// Options read from the page URL, for local test runs.
//   ?debug         show the data on the page instead of uploading it
//   skip_stories   leave out both stories (only together with ?debug, so a
//                  participant's run can never skip them)
export function readUrlOptions(search) {
  const params = new URLSearchParams(search);
  const debug = params.has("debug");
  const skipStories = params.has("skip_stories");
  if (skipStories && !debug) {
    throw new Error("url_options: skip_stories is only allowed together with debug.");
  }
  return { uploadMode: debug ? "show-only" : "upload", skipStories };
}
