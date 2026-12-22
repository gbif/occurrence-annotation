import { useEffect, useState, type FormEvent, type ReactNode } from 'react';
import { Link, useParams } from 'react-router-dom';
import { ArrowLeft, ExternalLink, Loader2 } from 'lucide-react';
import { Button } from './ui/button';
import { Card, CardContent, CardHeader, CardTitle } from './ui/card';
import { Label } from './ui/label';
import { Textarea } from './ui/textarea';
import { Toaster } from './ui/sonner';
import { LoginButton } from './LoginButton';
import { RuleMapPreview } from './RuleMapPreview';
import { getAnnotationApiUrl } from '../utils/apiConfig';
import { getAnnotationColor, type AnnotationVocabularyTerm } from '../utils/annotationColor';
import { getSpeciesInfo } from '../utils/speciesCache';
import { fetchRulePageJson, postRuleComment } from '../utils/rulePageData';

interface Rule {
  id: number;
  taxonKey: string | null;
  datasetKey: string | null;
  checklistKey: string | null;
  checklistDoi: string | null;
  geometry: string;
  annotation: string;
  basisOfRecord: string[] | null;
  basisOfRecordNegated: boolean | null;
  yearRange: string | null;
  rulesetId: number | null;
  projectId: number | null;
  supportedBy: string[] | null;
  contestedBy: string[] | null;
  created: string;
  createdBy: string;
  deleted: string | null;
  deletedBy: string | null;
}

interface RuleComment {
  id: number;
  comment: string;
  created: string;
  createdBy: string;
}

interface SpeciesInfo {
  scientificName: string;
  scientificNameAuthorship?: string;
  vernacularName?: string;
}

type ResourceStatus = 'idle' | 'loading' | 'ready' | 'error';

interface Resource<T> {
  key: string | null;
  status: ResourceStatus;
  data?: T | null;
  error?: string;
}

function useJsonResource<T>(url: string | null, allowEmpty = false, refresh = 0): Resource<T> {
  const [resource, setResource] = useState<Resource<T>>({ key: null, status: 'idle' });

  useEffect(() => {
    if (!url) return;
    const controller = new AbortController();
    setResource({ key: url, status: 'loading' });

    const load = async () => {
      try {
        const data = await fetchRulePageJson<T>(url, controller.signal, allowEmpty);
        if (controller.signal.aborted) return;
        setResource({ key: url, status: 'ready', data });
      } catch (error) {
        if (controller.signal.aborted) return;
        console.error(`Failed to load ${url}:`, error);
        setResource({
          key: url,
          status: 'error',
          error: error instanceof Error ? error.message : 'Unknown error',
        });
      }
    };

    void load();
    return () => controller.abort();
  }, [url, allowEmpty, refresh]);

  if (!url) return { key: null, status: 'idle' };
  return resource.key === url ? resource : { key: url, status: 'loading' };
}

function useSpecies(taxonKey: string | null): Resource<SpeciesInfo> {
  const [resource, setResource] = useState<Resource<SpeciesInfo>>({ key: null, status: 'idle' });

  useEffect(() => {
    if (!taxonKey) return;
    let active = true;
    setResource({ key: taxonKey, status: 'loading' });
    void getSpeciesInfo(taxonKey).then(data => {
      if (!active) return;
      setResource(data
        ? { key: taxonKey, status: 'ready', data }
        : { key: taxonKey, status: 'error', error: 'Species details unavailable' });
    }).catch(error => {
      if (!active) return;
      console.error(`Failed to load species ${taxonKey}:`, error);
      setResource({ key: taxonKey, status: 'error', error: 'Species details unavailable' });
    });
    return () => { active = false; };
  }, [taxonKey]);

  if (!taxonKey) return { key: null, status: 'idle' };
  return resource.key === taxonKey ? resource : { key: taxonKey, status: 'loading' };
}

function formatDate(value: string): string {
  const date = new Date(value);
  return Number.isNaN(date.getTime()) ? value : date.toLocaleString();
}

function Detail({ label, children }: { label: string; children: ReactNode }) {
  return (
    <div className="space-y-0.5">
      <dt className="text-xs text-gray-500">{label}</dt>
      <dd className="break-words text-sm text-gray-800">{children}</dd>
    </div>
  );
}

function UserLink({ username }: { username: string }) {
  return <Link className="text-green-700 hover:underline" to={`/user/${encodeURIComponent(username)}?tab=rules`}>{username}</Link>;
}

function Votes({ label, users }: { label: string; users: string[] | null }) {
  return (
    <div>
      <p className="text-sm font-medium text-gray-800">
        {label} <span className="text-gray-500">{Array.isArray(users) ? users.length : 'unavailable'}</span>
      </p>
      {Array.isArray(users) && users.length > 0 && (
        <p className="mt-1 break-words text-sm">
          {users.map((user, index) => (
            <span key={user}>{index > 0 && ', '}<UserLink username={user} /></span>
          ))}
        </p>
      )}
    </div>
  );
}

function RuleComments({ ruleId }: { ruleId: number }) {
  const [refresh, setRefresh] = useState(0);
  const [isLoggedIn, setIsLoggedIn] = useState(() => !!sessionStorage.getItem('gbifAuth'));
  const [comment, setComment] = useState('');
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [success, setSuccess] = useState(false);
  const commentsUrl = getAnnotationApiUrl(`/rule/${ruleId}/comment`);
  const comments = useJsonResource<RuleComment[]>(commentsUrl, false, refresh);

  const handleSubmit = async (event: FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    if (submitting) return;
    setError(null);
    setSuccess(false);
    setSubmitting(true);
    try {
      await postRuleComment(commentsUrl, sessionStorage.getItem('gbifAuth'), comment);
      setComment('');
      setSuccess(true);
      setRefresh(current => current + 1);
    } catch (err) {
      console.error('Error adding comment:', err);
      setError(err instanceof Error ? err.message : 'Failed to add comment.');
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <div className="border-t pt-3">
      <div className="mb-3 flex flex-wrap items-center justify-between gap-2">
        <h2 className="text-sm font-medium text-gray-800">Comments</h2>
        <LoginButton onAuthChange={() => setIsLoggedIn(!!sessionStorage.getItem('gbifAuth'))} />
      </div>
      {comments.status === 'loading' && <p className="text-sm text-gray-500">Loading comments...</p>}
      {comments.status === 'error' && <p role="alert" className="text-sm text-red-700">Unable to load comments: {comments.error}</p>}
      {comments.status === 'ready' && !Array.isArray(comments.data) && <p role="alert" className="text-sm text-red-700">Unable to load comments: unexpected response.</p>}
      {Array.isArray(comments.data) && (comments.data.length ? (
        <div className="space-y-2">
          {comments.data.map(item => (
            <article key={item.id} className="rounded-md bg-gray-50 p-3">
              <p className="whitespace-pre-wrap break-words text-sm text-gray-800">{item.comment}</p>
              <p className="mt-2 text-xs text-gray-500"><UserLink username={item.createdBy} /> · {formatDate(item.created)}</p>
            </article>
          ))}
        </div>
      ) : <p className="text-sm text-gray-500">No comments yet.</p>)}
      {isLoggedIn ? (
        <form onSubmit={handleSubmit} className="mt-4 space-y-2">
          <Label htmlFor="rule-comment">Add a comment</Label>
          <Textarea
            id="rule-comment"
            value={comment}
            onChange={event => {
              setComment(event.target.value);
              setError(null);
              setSuccess(false);
            }}
            placeholder="Write a comment..."
            disabled={submitting}
            rows={3}
          />
          {error && <p role="alert" className="text-sm text-red-700">{error}</p>}
          {success && <p role="status" className="text-sm text-green-700">Comment added.</p>}
          <Button type="submit" size="sm" disabled={submitting || !comment.trim()}>
            {submitting && <Loader2 className="h-4 w-4 animate-spin" />}
            {submitting ? 'Posting...' : 'Post comment'}
          </Button>
        </form>
      ) : (
        <p className="mt-3 text-sm text-gray-500">Log in to add a comment.</p>
      )}
    </div>
  );
}

export function RulePage() {
  const { ruleId } = useParams<{ ruleId: string }>();
  const numericId = Number(ruleId);
  const validId = !!ruleId && /^\d+$/.test(ruleId) && Number.isSafeInteger(numericId) && numericId > 0 && numericId <= 2147483647;
  const apiUrl = validId ? getAnnotationApiUrl(`/rule/${numericId}`) : null;
  const ruleResource = useJsonResource<Rule>(apiUrl, true);
  const rule = ruleResource.status === 'ready' && ruleResource.data && typeof ruleResource.data.id === 'number'
    ? ruleResource.data
    : null;
  const species = useSpecies(rule?.taxonKey ? String(rule.taxonKey) : null);
  const project = useJsonResource<{ name: string }>(rule?.projectId ? getAnnotationApiUrl(`/project/${rule.projectId}`) : null);
  const vocabulary = useJsonResource<AnnotationVocabularyTerm[]>(rule?.projectId ? getAnnotationApiUrl(`/project/${rule.projectId}/vocabulary`) : null);
  const terms = rule?.projectId ? (Array.isArray(vocabulary.data) ? vocabulary.data : undefined) : [];
  const color = getAnnotationColor(rule?.annotation, terms);

  useEffect(() => {
    const previousTitle = document.title;
    document.title = validId ? `Rule ${numericId} | GBIF Occurrence Annotations` : 'Rule | GBIF Occurrence Annotations';
    return () => { document.title = previousTitle; };
  }, [numericId, validId]);

  return (
    <div className="min-h-screen bg-gray-50">
      <Toaster position="bottom-center" />
      <header className="border-b bg-white">
        <div className="mx-auto flex max-w-6xl flex-wrap items-center gap-3 px-4 py-3 sm:px-6">
          <Button asChild variant="ghost" size="sm">
            <Link to="/"><ArrowLeft className="h-4 w-4" /> Map</Link>
          </Button>
          <h1 className="min-w-0 flex-1 text-xl font-semibold text-gray-900">
            {validId ? `Rule ${numericId}` : 'Rule'}
          </h1>
          {apiUrl && (
            <Button asChild variant="outline" size="sm">
              <a href={apiUrl} target="_blank" rel="noopener noreferrer">
                <ExternalLink className="h-4 w-4" /> API
              </a>
            </Button>
          )}
        </div>
      </header>

      <main className="mx-auto max-w-6xl space-y-3 p-4 sm:px-6">
        {!validId ? (
          <p role="alert" className="rounded-lg border bg-white p-4 text-sm text-red-700">Invalid rule ID.</p>
        ) : ruleResource.status === 'loading' ? (
          <p className="flex items-center gap-2 rounded-lg border bg-white p-4 text-sm text-gray-600">
            <Loader2 className="h-4 w-4 animate-spin" /> Loading rule...
          </p>
        ) : ruleResource.status === 'error' ? (
          <p role="alert" className="rounded-lg border bg-white p-4 text-sm text-red-700">
            {ruleResource.error === 'HTTP 404' ? 'Rule not found.' : `Unable to load rule: ${ruleResource.error}`}
          </p>
        ) : !rule ? (
          <p role="alert" className="rounded-lg border bg-white p-4 text-sm text-red-700">
            {ruleResource.data === null ? 'Rule not found.' : 'Unable to load rule: unexpected response.'}
          </p>
        ) : (
          <>
            {rule.deleted && (
              <div role="status" className="rounded-lg border border-red-200 bg-red-50 px-4 py-3 text-sm text-red-800">
                This rule was deleted {formatDate(rule.deleted)}{rule.deletedBy && <> by <UserLink username={rule.deletedBy} /></>}.
              </div>
            )}

            <div className="flex flex-wrap items-center gap-3 rounded-lg border bg-white px-4 py-3">
              <span className="inline-flex items-center gap-2 text-sm font-medium text-gray-800">
                <span aria-hidden="true" className="h-2.5 w-2.5 rounded-full" style={{ backgroundColor: color }} />
                <span className="capitalize">{rule.annotation?.toLowerCase().replace(/_/g, ' ') || 'Unknown annotation'}</span>
              </span>
              <span className="text-sm text-gray-500">
                Created {formatDate(rule.created)} by <UserLink username={rule.createdBy} />
              </span>
              {rule.projectId && (vocabulary.status === 'error' || (vocabulary.status === 'ready' && !Array.isArray(vocabulary.data))) && (
                <span className="text-xs text-gray-500">Project annotation colors unavailable.</span>
              )}
            </div>

            <div className="grid gap-3 lg:grid-cols-3">
              <Card className="gap-3 lg:col-span-2">
                <CardHeader className="px-4 pt-4">
                  <CardTitle className="text-sm font-semibold">Rule area</CardTitle>
                </CardHeader>
                <CardContent className="space-y-3 px-4 [&:last-child]:pb-4">
                  <RuleMapPreview geometry={rule.geometry || ''} color={color} height={384} />
                  <details className="text-sm text-gray-600">
                    <summary className="cursor-pointer hover:text-gray-900">Geometry (WKT)</summary>
                    <pre className="mt-2 max-h-48 overflow-auto whitespace-pre-wrap break-all rounded bg-gray-50 p-3 text-xs">{rule.geometry || 'Not available'}</pre>
                  </details>
                </CardContent>
              </Card>

              <Card className="gap-3">
                <CardHeader className="px-4 pt-4">
                  <CardTitle className="text-sm font-semibold">Rule details</CardTitle>
                </CardHeader>
                <CardContent className="px-4 [&:last-child]:pb-4">
                  <dl className="space-y-3">
                    <Detail label="Taxon">
                      {rule.taxonKey ? (
                        <>
                          <Link to={`/?${new URLSearchParams({ taxonKey: String(rule.taxonKey) }).toString()}`} className="text-green-700 hover:underline">
                            {species.data?.scientificName ? <i>{species.data.scientificName}</i> : `Taxon ${rule.taxonKey}`}
                          </Link>
                          {species.data?.scientificNameAuthorship && <span className="ml-1 text-xs text-gray-500">{species.data.scientificNameAuthorship}</span>}
                          {species.data?.vernacularName && <div className="text-xs text-gray-500">{species.data.vernacularName}</div>}
                          <div className="text-xs text-gray-500">Taxon key: {rule.taxonKey}</div>
                          {species.status === 'loading' && <div className="text-xs text-gray-500">Loading species details...</div>}
                          {species.status === 'error' && <div className="text-xs text-gray-500">Species details unavailable.</div>}
                        </>
                      ) : 'Not specified'}
                    </Detail>
                    <Detail label="Project">
                      {rule.projectId ? (
                        <>
                          <Link to={`/project/${rule.projectId}`} className="text-green-700 hover:underline">
                            {project.data?.name || `Project #${rule.projectId}`}
                          </Link>
                          {project.status === 'error' && <div className="text-xs text-gray-500">Project details unavailable.</div>}
                        </>
                      ) : 'Not specified'}
                    </Detail>
                    <Detail label="Basis of record">
                      {rule.basisOfRecord?.length
                        ? <>{rule.basisOfRecordNegated && 'Excluding: '}{rule.basisOfRecord.map(item => item.replace(/_/g, ' ')).join(', ')}</>
                        : 'Not specified'}
                    </Detail>
                    <Detail label="Year range">{rule.yearRange || 'Not specified'}</Detail>
                    <Detail label="Dataset">
                      {rule.datasetKey ? <a href={`https://www.gbif.org/dataset/${encodeURIComponent(rule.datasetKey)}`} target="_blank" rel="noopener noreferrer" className="text-green-700 hover:underline">{rule.datasetKey}</a> : 'Not specified'}
                    </Detail>
                    {rule.checklistKey && <Detail label="Checklist key">{rule.checklistKey}</Detail>}
                    {rule.checklistDoi && <Detail label="Checklist DOI">{rule.checklistDoi}</Detail>}
                    {rule.rulesetId != null && <Detail label="Ruleset ID">{rule.rulesetId}</Detail>}
                  </dl>
                </CardContent>
              </Card>
            </div>

            <Card className="gap-3">
              <CardHeader className="px-4 pt-4">
                <CardTitle className="text-sm font-semibold">Discussion</CardTitle>
              </CardHeader>
              <CardContent className="space-y-4 px-4 [&:last-child]:pb-4">
                <div className="grid gap-3 sm:grid-cols-2">
                  <Votes label="Support" users={rule.supportedBy} />
                  <Votes label="Contest" users={rule.contestedBy} />
                </div>
                <RuleComments key={rule.id} ruleId={rule.id} />
              </CardContent>
            </Card>
          </>
        )}
      </main>
    </div>
  );
}
