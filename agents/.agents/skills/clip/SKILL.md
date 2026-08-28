---
name: clip
description: Produce or re-emit a clipboard-ready payload without surrounding commentary. Use only when explicitly invoked with $clip, either in the current request to make that turn's final response clean or in a follow-up to extract content from a preceding response.
---

# Clip

Return only the requested payload in the final response.

- When invoked with a task, complete the task and make its final response clipboard-ready.
- When invoked after a response, re-emit only the selected content. Do not rewrite or improve extracted content unless requested.
- With no selector, use the sole obvious payload. If multiple payloads are plausible, ask a concise clarification.
- Output shell commands as plain text without backticks or Markdown code fences. Preserve necessary whitespace and line breaks.
- Preserve useful Markdown formatting for prose, quotations, lists, links, and other text.
- Omit introductions, labels, explanations, summaries, and follow-up offers.
- Follow any explicit formatting instructions from the user.
