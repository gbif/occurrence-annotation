export interface AnnotationVocabularyTerm {
  term: string;
  color: string;
}

const defaultAnnotationColors: Record<string, string> = {
  SUSPICIOUS: '#ef4444',
  NATIVE: '#22c55e',
  MANAGED: '#a855f7',
  FORMER: '#f97316',
  VAGRANT: '#06b6d4',
  INTRODUCED: '#3b82f6',
  VALID: '#22c55e',
  INVALID: '#ef4444',
};

export function getAnnotationColor(
  annotation: string | undefined,
  vocabulary: AnnotationVocabularyTerm[] | undefined,
): string {
  if (!vocabulary) return '#6b7280';
  const term = annotation?.toUpperCase() || '';
  if (vocabulary.length > 0) {
    return vocabulary.find(item => item.term.toUpperCase() === term)?.color || '#6b7280';
  }
  return defaultAnnotationColors[term] || '#6b7280';
}
