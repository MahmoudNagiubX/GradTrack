import { useCallback, useEffect, useRef, useState, type FormEvent } from 'react';
import {
  ALLOWED_DOCUMENT_EXTENSIONS,
  ApiError,
  formatBytes,
  GradTrackApiClient,
  isSafeHttpsUrl,
  MAX_DOCUMENT_UPLOAD_BYTES,
  triggerBlobDownload,
  validateUploadFile,
} from '../api/client';
import type {
  InventoryAttachmentResponse,
  InventoryBudgetSummary,
  InventoryItemResponse,
  InventoryStatus,
  TeamResponse,
  UserProfileResponse,
} from '../api/types';
import {
  GRingSpinner,
  InventoryStatusChip,
} from './BrandMark';
import { EmptyState } from './EmptyState';

interface InventoryViewProps {
  client: GradTrackApiClient;
  user: UserProfileResponse;
  teams: TeamResponse[];
  selectedTeamId: string | null;
  onSelectTeam: (teamId: string) => void;
  onUnauthorized: () => void;
}

const INVENTORY_STATUSES: InventoryStatus[] = ['planned', 'ordered', 'received', 'used'];

function formatDecimalCost(value: string | number | null | undefined): string {
  if (value === null || value === undefined || value === '') return '—';
  return String(value);
}

export function InventoryView({
  client,
  user,
  teams,
  selectedTeamId,
  onSelectTeam,
  onUnauthorized,
}: InventoryViewProps) {
  const [items, setItems] = useState<InventoryItemResponse[]>([]);
  const [summary, setSummary] = useState<InventoryBudgetSummary | null>(null);
  const [filterStatus, setFilterStatus] = useState<InventoryStatus | 'all'>('all');
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [mutationError, setMutationError] = useState<string | null>(null);
  const [toast, setToast] = useState<string | null>(null);

  // Leader add item state
  const [createOpen, setCreateOpen] = useState(false);
  const [name, setName] = useState('');
  const [quantity, setQuantity] = useState('1');
  const [unit, setUnit] = useState('pcs');
  const [supplier, setSupplier] = useState('');
  const [expectedUnitCost, setExpectedUnitCost] = useState('');
  const [actualUnitCost, setActualUnitCost] = useState('');
  const [productUrl, setProductUrl] = useState('');
  const [status, setStatus] = useState<InventoryStatus>('planned');
  const [creating, setCreating] = useState(false);

  // Attachments per selected item
  const [selectedItemId, setSelectedItemId] = useState<string | null>(null);
  const [attachments, setAttachments] = useState<InventoryAttachmentResponse[]>([]);
  const [attLoading, setAttLoading] = useState(false);
  const [attFile, setAttFile] = useState<File | null>(null);
  const [attUploading, setAttUploading] = useState(false);
  const [downloadingId, setDownloadingId] = useState<string | null>(null);
  const [busyItemId, setBusyItemId] = useState<string | null>(null);

  const requestSeqRef = useRef(0);
  const attSeqRef = useRef(0);
  const selectedTeam = teams.find((t) => t.id === selectedTeamId) ?? null;
  const isLeader = Boolean(
    selectedTeam?.members.some((m) => m.user_id === user.id && m.role === 'leader'),
  );

  const loadInventory = useCallback(
    async (teamId: string, statusFilter: InventoryStatus | 'all') => {
      const seq = ++requestSeqRef.current;
      setLoading(true);
      setError(null);
      try {
        const [rows, budget] = await Promise.all([
          client.listInventory(teamId, statusFilter === 'all' ? undefined : statusFilter),
          client.getInventorySummary(teamId),
        ]);
        if (requestSeqRef.current !== seq) return;
        setItems(rows);
        setSummary(budget);
      } catch (err) {
        if (requestSeqRef.current !== seq) return;
        if (err instanceof ApiError && err.status === 401) {
          onUnauthorized();
          return;
        }
        setError(err instanceof Error ? err.message : 'Unable to load inventory.');
      } finally {
        if (requestSeqRef.current === seq) {
          setLoading(false);
        }
      }
    },
    [client, onUnauthorized],
  );

  const loadAttachments = useCallback(
    async (teamId: string, itemId: string) => {
      const seq = ++attSeqRef.current;
      setAttLoading(true);
      setAttachments([]);
      try {
        const list = await client.listInventoryAttachments(teamId, itemId);
        if (attSeqRef.current !== seq) return;
        setAttachments(list);
      } catch (err) {
        if (attSeqRef.current !== seq) return;
        if (err instanceof ApiError && err.status === 401) {
          onUnauthorized();
          return;
        }
        setMutationError(err instanceof Error ? err.message : 'Unable to load attachments.');
      } finally {
        if (attSeqRef.current === seq) {
          setAttLoading(false);
        }
      }
    },
    [client, onUnauthorized],
  );

  useEffect(() => {
    attSeqRef.current += 1;
    setItems([]);
    setSummary(null);
    setSelectedItemId(null);
    setAttachments([]);
    setAttLoading(false);
    setAttFile(null);
    setError(null);
    setMutationError(null);
    setToast(null);
    if (selectedTeam) {
      void loadInventory(selectedTeam.id, filterStatus);
    } else {
      requestSeqRef.current += 1;
    }
  }, [selectedTeam, filterStatus, loadInventory]);

  useEffect(() => {
    if (selectedTeam && selectedItemId) {
      setAttFile(null);
      void loadAttachments(selectedTeam.id, selectedItemId);
    } else {
      attSeqRef.current += 1;
      setAttachments([]);
      setAttLoading(false);
      setAttFile(null);
    }
  }, [selectedTeam, selectedItemId, loadAttachments]);

  async function handleCreateItem(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!selectedTeam || !isLeader || creating) return;
    setMutationError(null);
    setToast(null);

    const trimmedName = name.trim();
    if (!trimmedName) {
      setMutationError('Enter a component or material name.');
      return;
    }
    if (!/^\d+(\.\d{1,3})?$/.test(quantity.trim()) || Number(quantity.trim()) <= 0) {
      setMutationError('Quantity must be a positive decimal (up to 3 decimal places).');
      return;
    }
    if (expectedUnitCost.trim() && !/^\d+(\.\d{1,2})?$/.test(expectedUnitCost.trim())) {
      setMutationError('Expected unit cost must be a valid non-negative decimal (2 decimals max).');
      return;
    }
    if (actualUnitCost.trim() && !/^\d+(\.\d{1,2})?$/.test(actualUnitCost.trim())) {
      setMutationError('Actual unit cost must be a valid non-negative decimal (2 decimals max).');
      return;
    }
    let validatedUrl: string | null = null;
    if (productUrl.trim()) {
      validatedUrl = isSafeHttpsUrl(productUrl.trim());
      if (!validatedUrl) {
        setMutationError('Product URL must be a valid public https:// URL.');
        return;
      }
    }

    setCreating(true);
    try {
      const created = await client.createInventoryItem(selectedTeam.id, {
        name: trimmedName,
        quantity: quantity.trim(),
        unit: unit.trim() || null,
        status,
        supplier: supplier.trim() || null,
        expected_unit_cost: expectedUnitCost.trim() || null,
        actual_unit_cost: actualUnitCost.trim() || null,
        product_url: validatedUrl,
      });
      setName('');
      setQuantity('1');
      setSupplier('');
      setExpectedUnitCost('');
      setActualUnitCost('');
      setProductUrl('');
      setCreateOpen(false);
      setToast(`Added "${created.name}" to inventory.`);
      await loadInventory(selectedTeam.id, filterStatus);
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setMutationError(err instanceof Error ? err.message : 'Unable to add inventory item.');
    } finally {
      setCreating(false);
    }
  }

  async function handleStatusChange(item: InventoryItemResponse, nextStatus: InventoryStatus) {
    if (!selectedTeam || busyItemId === item.id) return;
    setBusyItemId(item.id);
    setMutationError(null);
    try {
      await client.updateInventoryStatus(selectedTeam.id, item.id, nextStatus);
      setToast(`Updated "${item.name}" to ${nextStatus}.`);
      await loadInventory(selectedTeam.id, filterStatus);
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setMutationError(err instanceof Error ? err.message : 'Unable to update status.');
    } finally {
      setBusyItemId(null);
    }
  }

  async function handleDeleteItem(item: InventoryItemResponse) {
    if (!selectedTeam || !isLeader || busyItemId === item.id) return;
    setBusyItemId(item.id);
    setMutationError(null);
    try {
      await client.deleteInventoryItem(selectedTeam.id, item.id);
      if (selectedItemId === item.id) {
        setSelectedItemId(null);
        setAttachments([]);
      }
      setToast(`Removed "${item.name}".`);
      await loadInventory(selectedTeam.id, filterStatus);
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setMutationError(err instanceof Error ? err.message : 'Unable to delete item.');
    } finally {
      setBusyItemId(null);
    }
  }

  async function handleUploadAttachment(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (!selectedTeam || !selectedItemId || !attFile || attUploading) return;
    const fileError = validateUploadFile(attFile, {
      maxBytes: MAX_DOCUMENT_UPLOAD_BYTES,
      allowedExtensions: ALLOWED_DOCUMENT_EXTENSIONS,
    });
    if (fileError) {
      setMutationError(fileError);
      return;
    }
    const seqBeforeUpload = attSeqRef.current;
    setAttUploading(true);
    setMutationError(null);
    try {
      await client.uploadInventoryAttachment(selectedTeam.id, selectedItemId, attFile);
      if (attSeqRef.current !== seqBeforeUpload) return;
      setAttFile(null);
      setToast('Uploaded inventory attachment.');
      await loadAttachments(selectedTeam.id, selectedItemId);
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setMutationError(err instanceof Error ? err.message : 'Unable to upload attachment.');
    } finally {
      setAttUploading(false);
    }
  }

  async function handleDownloadAttachment(att: InventoryAttachmentResponse) {
    if (!selectedTeam || !selectedItemId) return;
    setDownloadingId(att.id);
    setMutationError(null);
    try {
      const { blob, filename } = await client.downloadInventoryAttachment(
        selectedTeam.id,
        selectedItemId,
        att.id,
      );
      triggerBlobDownload(blob, filename ?? att.original_filename);
    } catch (err) {
      if (err instanceof ApiError && err.status === 401) {
        onUnauthorized();
        return;
      }
      setMutationError(err instanceof Error ? err.message : 'Unable to download attachment.');
    } finally {
      setDownloadingId(null);
    }
  }

  if (!selectedTeam) {
    return (
      <EmptyState
        variant="team"
        headingLevel="h1"
        eyebrow="Hardware Inventory"
        title="No team selected"
        description="Join or create a team to manage project hardware components and expenses."
        minHeight={260}
      />
    );
  }

  const selectedItem = items.find((i) => i.id === selectedItemId) ?? null;

  return (
    <div style={{ display: 'grid', gap: 20 }}>
      <header
        className="gt-rise"
        style={{
          display: 'flex',
          flexWrap: 'wrap',
          justifyContent: 'space-between',
          alignItems: 'flex-end',
          gap: 14,
        }}
      >
        <div>
          <div className="gt-eyebrow">Components &amp; Procurement</div>
          <h1 className="gt-h1" style={{ fontSize: 'clamp(26px, 3vw, 34px)', marginTop: 6 }}>
            {selectedTeam.name} Inventory
          </h1>
          <p style={{ margin: '6px 0 0', fontSize: 14, color: 'var(--gt-muted-ink)' }}>
            Track project hardware components, procurement status, receipts, and server-computed budget totals.
          </p>
        </div>
        <div style={{ display: 'flex', flexWrap: 'wrap', gap: 10, alignItems: 'center' }}>
          {teams.length > 1 && (
            <select
              aria-label="Select team"
              className="gt-select"
              value={selectedTeam.id}
              onChange={(e) => onSelectTeam(e.target.value)}
              style={{ width: 'auto', minWidth: 180 }}
            >
              {teams.map((t) => (
                <option key={t.id} value={t.id}>
                  {t.name}
                </option>
              ))}
            </select>
          )}
          <select
            aria-label="Filter inventory by status"
            className="gt-select"
            value={filterStatus}
            onChange={(e) => setFilterStatus(e.target.value as InventoryStatus | 'all')}
            style={{ width: 'auto', minWidth: 150 }}
          >
            <option value="all">All statuses</option>
            {INVENTORY_STATUSES.map((s) => (
              <option key={s} value={s}>
                {s[0].toUpperCase() + s.slice(1)}
              </option>
            ))}
          </select>
          {isLeader && (
            <button
              type="button"
              className="gt-btn-primary"
              onClick={() => setCreateOpen((prev) => !prev)}
            >
              {createOpen ? 'Close form' : 'Add item'}
            </button>
          )}
        </div>
      </header>

      {toast && <div role="status" className="gt-alert-success">{toast}</div>}
      {mutationError && <div role="alert" className="gt-alert-error">{mutationError}</div>}

      {summary && (
        <section className="gt-grid-3">
          <article className="gt-card">
            <div className="gt-eyebrow">Total Items</div>
            <div className="gt-h1 gt-tabular" style={{ fontSize: 30, marginTop: 6 }}>
              {summary.item_count}
            </div>
          </article>
          <article className="gt-card">
            <div className="gt-eyebrow">Expected Total Cost</div>
            <div className="gt-h1 gt-tabular" style={{ fontSize: 30, marginTop: 6 }}>
              {formatDecimalCost(summary.expected_total_cost)}
            </div>
          </article>
          <article className="gt-card">
            <div className="gt-eyebrow">Actual Total Cost</div>
            <div className="gt-h1 gt-tabular" style={{ fontSize: 30, marginTop: 6, color: 'var(--gt-burgundy)' }}>
              {formatDecimalCost(summary.actual_total_cost)}
            </div>
          </article>
        </section>
      )}

      {createOpen && isLeader && (
        <section className="gt-card gt-rise">
          <div className="gt-eyebrow">Leader Action</div>
          <h2 className="gt-h2" style={{ fontSize: 19, marginTop: 4 }}>
            Add Inventory Component
          </h2>
          <form onSubmit={handleCreateItem} style={{ marginTop: 12, display: 'grid', gap: 12 }}>
            <div className="gt-grid-3">
              <div>
                <label htmlFor="gt-inv-name" style={{ display: 'block', fontSize: 13, fontWeight: 700, marginBottom: 6 }}>
                  Component name
                </label>
                <input
                  id="gt-inv-name"
                  type="text"
                  className="gt-input"
                  placeholder="e.g., ESP32-S3 DevKit"
                  value={name}
                  onChange={(e) => setName(e.target.value)}
                  disabled={creating}
                />
              </div>
              <div>
                <label htmlFor="gt-inv-qty" style={{ display: 'block', fontSize: 13, fontWeight: 700, marginBottom: 6 }}>
                  Quantity
                </label>
                <input
                  id="gt-inv-qty"
                  type="text"
                  className="gt-input"
                  value={quantity}
                  onChange={(e) => setQuantity(e.target.value)}
                  disabled={creating}
                />
              </div>
              <div>
                <label htmlFor="gt-inv-unit" style={{ display: 'block', fontSize: 13, fontWeight: 700, marginBottom: 6 }}>
                  Unit
                </label>
                <input
                  id="gt-inv-unit"
                  type="text"
                  className="gt-input"
                  placeholder="pcs"
                  value={unit}
                  onChange={(e) => setUnit(e.target.value)}
                  disabled={creating}
                />
              </div>
            </div>

            <div className="gt-grid-3">
              <div>
                <label htmlFor="gt-inv-expected" style={{ display: 'block', fontSize: 13, fontWeight: 700, marginBottom: 6 }}>
                  Expected unit cost
                </label>
                <input
                  id="gt-inv-expected"
                  type="text"
                  className="gt-input"
                  placeholder="12.50"
                  value={expectedUnitCost}
                  onChange={(e) => setExpectedUnitCost(e.target.value)}
                  disabled={creating}
                />
              </div>
              <div>
                <label htmlFor="gt-inv-actual" style={{ display: 'block', fontSize: 13, fontWeight: 700, marginBottom: 6 }}>
                  Actual unit cost
                </label>
                <input
                  id="gt-inv-actual"
                  type="text"
                  className="gt-input"
                  placeholder="11.80"
                  value={actualUnitCost}
                  onChange={(e) => setActualUnitCost(e.target.value)}
                  disabled={creating}
                />
              </div>
              <div>
                <label htmlFor="gt-inv-status" style={{ display: 'block', fontSize: 13, fontWeight: 700, marginBottom: 6 }}>
                  Initial status
                </label>
                <select
                  id="gt-inv-status"
                  className="gt-select"
                  value={status}
                  onChange={(e) => setStatus(e.target.value as InventoryStatus)}
                  disabled={creating}
                >
                  {INVENTORY_STATUSES.map((s) => (
                    <option key={s} value={s}>
                      {s}
                    </option>
                  ))}
                </select>
              </div>
            </div>

            <div className="gt-grid-2">
              <div>
                <label htmlFor="gt-inv-supplier" style={{ display: 'block', fontSize: 13, fontWeight: 700, marginBottom: 6 }}>
                  Supplier (optional)
                </label>
                <input
                  id="gt-inv-supplier"
                  type="text"
                  className="gt-input"
                  placeholder="DigiKey / local electronics shop"
                  value={supplier}
                  onChange={(e) => setSupplier(e.target.value)}
                  disabled={creating}
                />
              </div>
              <div>
                <label htmlFor="gt-inv-url" style={{ display: 'block', fontSize: 13, fontWeight: 700, marginBottom: 6 }}>
                  Product URL (https://, optional)
                </label>
                <input
                  id="gt-inv-url"
                  type="url"
                  className="gt-input"
                  placeholder="https://..."
                  value={productUrl}
                  onChange={(e) => setProductUrl(e.target.value)}
                  disabled={creating}
                />
              </div>
            </div>

            <div style={{ display: 'flex', gap: 10, justifyContent: 'flex-end' }}>
              <button type="button" className="gt-btn-outline" onClick={() => setCreateOpen(false)}>
                Cancel
              </button>
              <button type="submit" className="gt-btn-primary" disabled={creating}>
                {creating ? <GRingSpinner inverse label="Adding..." /> : 'Save item'}
              </button>
            </div>
          </form>
        </section>
      )}

      {loading && items.length === 0 ? (
        <div className="gt-card" style={{ display: 'grid', placeItems: 'center', minHeight: 180 }}>
          <GRingSpinner label="Loading inventory..." />
        </div>
      ) : error ? (
        <div className="gt-card" role="alert">
          <div className="gt-eyebrow">Inventory Error</div>
          <p style={{ margin: '8px 0 14px', color: 'var(--gt-muted-ink)' }}>{error}</p>
          <button
            type="button"
            className="gt-btn-primary"
            onClick={() => void loadInventory(selectedTeam.id, filterStatus)}
          >
            Retry
          </button>
        </div>
      ) : items.length === 0 ? (
        filterStatus !== 'all' && (summary?.item_count ?? 0) > 0 ? (
          <EmptyState
            variant="filter"
            eyebrow="Filtered Inventory"
            title={`No ${filterStatus} items`}
            description={`No hardware components currently have the "${filterStatus}" status.`}
            minHeight={240}
            action={
              <button
                type="button"
                className="gt-btn-outline"
                onClick={() => setFilterStatus('all')}
              >
                Show all items
              </button>
            }
          />
        ) : (
          <EmptyState
            variant="inventory"
            eyebrow="Empty Inventory"
            title="No components logged yet"
            description="No hardware components or materials recorded yet."
            minHeight={250}
            action={
              isLeader && !createOpen ? (
                <button
                  type="button"
                  className="gt-btn-primary"
                  onClick={() => setCreateOpen(true)}
                >
                  Add first item
                </button>
              ) : undefined
            }
          />
        )
      ) : (
        <section className="gt-card">
          <ul style={{ listStyle: 'none', padding: 0, margin: 0, display: 'grid', gap: 10 }}>
            {items.map((item) => {
              const safeUrl = isSafeHttpsUrl(item.product_url);
              return (
                <li
                  key={item.id}
                  style={{
                    padding: 14,
                    borderRadius: 16,
                    border: '1px solid var(--gt-border)',
                    display: 'flex',
                    flexWrap: 'wrap',
                    justifyContent: 'space-between',
                    alignItems: 'center',
                    gap: 12,
                  }}
                >
                  <div>
                    <div style={{ display: 'flex', alignItems: 'center', gap: 8, flexWrap: 'wrap' }}>
                      <strong style={{ fontSize: 15 }}>{item.name}</strong>
                      <InventoryStatusChip status={item.status} />
                    </div>
                    <div className="gt-tabular" style={{ fontSize: 12, color: 'var(--gt-muted-ink)', marginTop: 4 }}>
                      Qty: {item.quantity} {item.unit ?? ''} · Expected unit: {formatDecimalCost(item.expected_unit_cost)} · Actual unit:{' '}
                      {formatDecimalCost(item.actual_unit_cost)}
                      {item.supplier ? ` · ${item.supplier}` : ''}
                    </div>
                    {safeUrl && (
                      <div style={{ marginTop: 4, fontSize: 12 }}>
                        <a href={safeUrl} target="_blank" rel="noreferrer">
                          Open supplier link
                        </a>
                      </div>
                    )}
                  </div>

                  <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8, alignItems: 'center' }}>
                    <select
                      aria-label={`Change status for ${item.name}`}
                      className="gt-select"
                      style={{ width: 'auto', height: 34, fontSize: 12 }}
                      value={item.status}
                      disabled={busyItemId === item.id}
                      onChange={(e) =>
                        void handleStatusChange(item, e.target.value as InventoryStatus)
                      }
                    >
                      {INVENTORY_STATUSES.map((s) => (
                        <option key={s} value={s}>
                          {s}
                        </option>
                      ))}
                    </select>
                    <button
                      type="button"
                      className="gt-btn-outline gt-btn-sm"
                      onClick={() => setSelectedItemId(item.id)}
                    >
                      Files
                    </button>
                    {isLeader && (
                      <button
                        type="button"
                        className="gt-btn-danger-outline gt-btn-sm"
                        disabled={busyItemId === item.id}
                        onClick={() => void handleDeleteItem(item)}
                      >
                        Delete
                      </button>
                    )}
                  </div>
                </li>
              );
            })}
          </ul>
        </section>
      )}

      {selectedItem && (
        <section className="gt-card gt-rise">
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
            <div>
              <div className="gt-eyebrow">Item Attachments</div>
              <h2 className="gt-h2" style={{ fontSize: 18, marginTop: 4 }}>
                {selectedItem.name} Files ({attachments.length})
              </h2>
            </div>
            <button
              type="button"
              className="gt-btn-outline gt-btn-sm"
              onClick={() => setSelectedItemId(null)}
            >
              Close
            </button>
          </div>

          {attLoading ? (
            <div style={{ marginTop: 12 }}>
              <GRingSpinner label="Loading attachments..." />
            </div>
          ) : attachments.length === 0 ? (
            <p style={{ margin: '10px 0 0', fontSize: 13, color: 'var(--gt-muted-ink)' }}>
              No receipts or photos uploaded for this item.
            </p>
          ) : (
            <ul style={{ listStyle: 'none', padding: 0, margin: '12px 0 0', display: 'grid', gap: 8 }}>
              {attachments.map((att) => (
                <li
                  key={att.id}
                  style={{
                    display: 'flex',
                    justifyContent: 'space-between',
                    alignItems: 'center',
                    padding: '8px 12px',
                    borderRadius: 12,
                    border: '1px solid var(--gt-border)',
                    fontSize: 13,
                  }}
                >
                  <span>
                    <strong>{att.original_filename}</strong> ({formatBytes(att.file_size_bytes)})
                  </span>
                  <button
                    type="button"
                    className="gt-btn-outline gt-btn-sm"
                    disabled={downloadingId === att.id}
                    onClick={() => void handleDownloadAttachment(att)}
                  >
                    {downloadingId === att.id ? 'Downloading...' : 'Download'}
                  </button>
                </li>
              ))}
            </ul>
          )}

          <form
            onSubmit={handleUploadAttachment}
            style={{ marginTop: 14, display: 'flex', flexWrap: 'wrap', gap: 10, alignItems: 'center' }}
          >
            <input
              aria-label="Upload inventory attachment"
              type="file"
              accept={ALLOWED_DOCUMENT_EXTENSIONS.join(',')}
              onChange={(e) => setAttFile(e.target.files?.[0] ?? null)}
              disabled={attUploading}
            />
            <button
              type="submit"
              className="gt-btn-primary gt-btn-sm"
              disabled={!attFile || attUploading}
            >
              {attUploading ? 'Uploading...' : 'Upload receipt/photo'}
            </button>
          </form>
        </section>
      )}
    </div>
  );
}
