import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { useState } from 'react';
import { Link } from 'react-router-dom';

import { EmptyState, ErrorState, LoadingState } from '../components/AsyncState';
import { DataPanel } from '../components/DataPanel';
import { Pagination } from '../components/Pagination';
import { PageHeader } from '../components/PageHeader';
import { SearchField } from '../components/SearchField';
import { StatusPill } from '../components/StatusPill';
import { adminGet, adminRequest } from '../lib/api';
import { formatDateTime } from '../lib/format';
import { useDebouncedValue } from '../lib/useDebouncedValue';
import type { AdminUserRecordResp, PageResponse } from '../lib/types';

type AiFilter = 'all' | 'enabled' | 'disabled';

const aiFilters: Array<{ value: AiFilter; label: string }> = [
  { value: 'all', label: '全部用户' },
  { value: 'enabled', label: '已授权 AI' },
  { value: 'disabled', label: '未授权' },
];

export function UsersPage() {
  const [query, setQuery] = useState('');
  const [page, setPage] = useState(1);
  const [aiFilter, setAiFilter] = useState<AiFilter>('all');
  const debouncedQuery = useDebouncedValue(query.trim(), 300);
  const users = useQuery({
    queryKey: ['admin-users', debouncedQuery, page, aiFilter],
    queryFn: () =>
      adminGet<PageResponse<AdminUserRecordResp>>('/api/admin/users', {
        keyword: debouncedQuery,
        aiEnabled:
          aiFilter === 'all' ? undefined : aiFilter === 'enabled',
        page,
        pageSize: 20,
      }),
  });


  return (
    <>
      <PageHeader
        title="用户管理"
        description="搜索用户、管理 AI 记账授权，并预览关联数据后删除云端账号。"
        action={
          <div className="w-full sm:w-80">
            <SearchField
              value={query}
              onChange={(value) => {
                setQuery(value);
                setPage(1);
              }}
              placeholder="搜索昵称、账号或 UUID"
            />
          </div>
        }
      />

      <div className="mb-4 flex flex-wrap gap-2" role="group" aria-label="AI 授权筛选">
        {aiFilters.map((filter) => (
          <button
            key={filter.value}
            type="button"
            aria-pressed={aiFilter === filter.value}
            onClick={() => {
              setAiFilter(filter.value);
              setPage(1);
            }}
            className={
              aiFilter === filter.value
                ? 'min-h-10 rounded-full bg-ledger-600 px-4 text-sm font-semibold text-white'
                : 'min-h-10 rounded-full border border-slate-200 bg-white px-4 text-sm text-slate-600 transition hover:border-ledger-400'
            }
          >
            {filter.label}
          </button>
        ))}
      </div>

      {users.isLoading && <LoadingState title="正在加载用户列表" />}
      {users.isError && (
        <ErrorState title="用户加载失败" message={users.error.message} />
      )}
      {users.data?.records.length === 0 && (
        <EmptyState title="没有找到用户" message="换一个关键词再试。" />
      )}
      {users.data && users.data.records.length > 0 && (
        <DataPanel title={`用户列表 · ${users.data.total}`}>
          {users.data.records.map((user) => (
            <article
              key={user.uuid}
              className="grid gap-4 px-5 py-4 lg:grid-cols-[1.2fr_0.8fr_0.8fr_auto] lg:items-center"
            >
              <div>
                <p className="font-medium text-ink-950">{user.nickname}</p>
                <p className="mt-1 font-mono text-xs text-slate-500">
                  {user.uuid}
                </p>
              </div>
              <div>
                <p className="text-sm text-slate-500">账号</p>
                <p className="mt-1 text-sm text-ink-800">{user.account}</p>
              </div>
              <div className="grid grid-cols-2 gap-4 lg:block">
                <p className="text-sm text-slate-500">账本</p>
                <p className="mt-1 font-mono text-sm text-ink-800">
                  拥有 {user.ledgerCount} · 加入 {user.joinedCount}
                </p>
              </div>
              <div className="space-y-3 lg:text-right">
                <div className="flex flex-wrap items-center justify-between gap-3 lg:justify-end">
                  <div>
                    <StatusPill tone={user.status === 1 ? 'success' : 'danger'}>
                      {user.status === 1 ? '正常' : '已禁用'}
                    </StatusPill>
                    <StatusPill tone={user.aiBookkeepingEnabled ? 'success' : 'neutral'}>
                      {user.aiBookkeepingEnabled ? '已授权 AI' : '未授权 AI'}
                    </StatusPill>
                    <p className="mt-2 font-mono text-xs text-slate-500 lg:mt-2">
                      {formatDateTime(user.updatedAt)}
                    </p>
                  </div>
                  <GrantControl user={user} />
                  <Link
                    to={`/users/${encodeURIComponent(user.uuid)}/delete`}
                    aria-label={`删除${user.nickname}的云端账号`}
                    className="inline-flex min-h-11 items-center text-sm font-medium text-rose-700 underline-offset-4 hover:underline"
                  >
                    删除账号
                  </Link>
                </div>
              </div>
            </article>
          ))}
        </DataPanel>
      )}
      {users.data && <Pagination label="用户列表分页" page={page} pageSize={users.data.pageSize} total={users.data.total} busy={users.isFetching} onChange={setPage} />}
    </>
  );
}

function GrantControl({ user }: { user: AdminUserRecordResp }) {
  const queryClient = useQueryClient();
  const [confirming, setConfirming] = useState(false);
  const [successMessage, setSuccessMessage] = useState('');
  const nextEnabled = !user.aiBookkeepingEnabled;
  const grant = useMutation({
    mutationFn: ({ uuid, enabled }: { uuid: string; enabled: boolean }) =>
      adminRequest<void>(`/api/admin/users/${encodeURIComponent(uuid)}/ai-bookkeeping-access`, {
        method: 'PUT',
        body: JSON.stringify({ enabled }),
      }),
    onSuccess: async (_data, variables) => {
      setConfirming(false);
      setSuccessMessage(variables.enabled
        ? 'AI 记账授权已开启，当日额度立即生效。'
        : 'AI 记账授权已撤销，该用户将无法继续调用。');
      await Promise.all([
        queryClient.invalidateQueries({ queryKey: ['admin-users'] }),
        queryClient.invalidateQueries({ queryKey: ['admin-audit-logs'] }),
      ]);
    },
  });

  return <div className="min-w-0 lg:text-right">
    <button type="button" disabled={grant.isPending} aria-busy={grant.isPending}
      onClick={() => { setSuccessMessage(''); setConfirming(true); }}
      className="min-h-11 rounded-xl border border-slate-200 bg-white px-3 py-2 text-sm text-ink-800 transition hover:border-ledger-500 active:scale-[0.98] disabled:cursor-not-allowed disabled:opacity-50">
      {grant.isPending ? '处理中…' : user.aiBookkeepingEnabled ? '撤销 AI 记账授权' : '授权 AI 记账'}
    </button>
    {successMessage && <p role="status" className="mt-1 max-w-64 text-xs font-medium text-emerald-700">{successMessage}</p>}
    {grant.isError && <p role="alert" className="mt-1 max-w-64 text-xs text-rose-700">授权更新失败：{grant.error.message}</p>}
    {confirming && (
      <div className="fixed inset-0 z-50 grid place-items-center bg-slate-950/40 p-4" role="dialog" aria-modal="true" aria-labelledby="ai-grant-confirm-title">
        <div className="w-full max-w-md rounded-2xl bg-white p-5 text-left shadow-xl">
          <h2 id="ai-grant-confirm-title" className="text-base font-semibold text-ink-950">
            {nextEnabled ? '确认授权 AI 记账？' : '确认撤销 AI 记账授权？'}
          </h2>
          <p className="mt-2 text-sm leading-6 text-slate-600">
            {nextEnabled
              ? '授权后该用户可调用文字与语音 AI 记账，消耗每日个人额度；仅对当前云端账号生效。'
              : '撤销后该用户将立即无法调用 AI 记账，已保存的流水不受影响。'}
          </p>
          <p className="mt-2 text-xs text-slate-500">目标：{user.nickname} · {user.account}</p>
          <div className="mt-5 flex flex-wrap justify-end gap-3">
            <button type="button" disabled={grant.isPending} onClick={() => setConfirming(false)}
              className="min-h-11 rounded-xl border border-slate-200 px-4 text-sm text-slate-600">
              取消
            </button>
            <button type="button" disabled={grant.isPending}
              onClick={() => { setConfirming(false); grant.mutate({ uuid: user.uuid, enabled: nextEnabled }); }}
              className="min-h-11 rounded-xl bg-ledger-600 px-4 text-sm font-semibold text-white disabled:opacity-50">
              {grant.isPending ? '处理中…' : nextEnabled ? '确认授权' : '确认撤销'}
            </button>
          </div>
        </div>
      </div>
    )}
  </div>;
}
