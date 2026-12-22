export async function fetchRulePageJson<T>(
  url: string,
  signal: AbortSignal,
  allowEmpty = false,
): Promise<T | null> {
  const response = await fetch(url, { signal });
  if (!response.ok) throw new Error(`HTTP ${response.status}`);
  const text = await response.text();
  const data: T | null = text.trim() ? JSON.parse(text) : null;
  if (data === null && !allowEmpty) throw new Error('Empty response');
  return data;
}

export async function postRuleComment(url: string, auth: string | null, comment: string): Promise<void> {
  const text = comment.trim();
  if (!text) throw new Error('Comment cannot be empty.');
  if (!auth) throw new Error('Please log in to GBIF to add comments.');

  const response = await fetch(url, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'Authorization': `Basic ${auth}`,
    },
    body: JSON.stringify({ comment: text }),
  });
  if (!response.ok) {
    if (response.status === 401) throw new Error('Authentication failed. Please log in again.');
    if (response.status === 403) throw new Error('Permission denied. You cannot comment on this rule.');
    if (response.status === 404) throw new Error('Rule not found.');
    throw new Error(`Failed to add comment (HTTP ${response.status}).`);
  }
}
