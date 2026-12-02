import { useQuery } from '@tanstack/react-query';
import { useState } from 'react';
import { Pagination } from '../components/Pagination';
import { AuditTarget } from '../components/AuditTarget';

import { EmptyState, ErrorState, LoadingState } from '../components/AsyncState';
import { DataPanel } from '../components/DataPanel';
import { PageHeader } from '../components/PageHeader';
import { adminGet } from '../lib/api';
import { adminActionLabel, formatDateTime } from '../lib/format';
import type { AdminAuditLogResp, PageResponse } from '../lib/types';

export function AuditPage() {
  const [page, setPage] = useState(1);
  const auditLogs = useQuery({
    queryKey: ['admin-audit-logs', page],
    queryFn: () =>
      adminGet<PageResponse<AdminAuditLogResp>>('/api/admin/audit-logs', {
        page,
        pageSize: 50,
      }),
  });

  return (
    <>
      <PageHeader
        title="审计日志"
        description="后台登录、退出和后续管理操作都会记录在这里。"
      />

      {auditLogs.isLoading && <LoadingState title="正在加载审计日志" />}
      {auditLogs.isError && (
        <ErrorState title="审计日志加载失败" message={auditLogs.error.message} />
      )}
      {auditLogs.data?.records.length === 0 && (
        <EmptyState title="暂无审计日志" message="后台操作会出现在这里。" />
      )}
      {auditLogs.data && auditLogs.data.records.length > 0 && (
        <DataPanel title={`最近日志 · ${auditLogs.data.total}`}>
          {auditLogs.data.records.map((log) => (
            <article
              key={log.uuid}
              className="grid gap-3 px-5 py-4 md:grid-cols-[1fr_0.8fr_auto] md:items-center"
            >
              <div>
                <p className="text-sm font-medium text-ink-950">
                  {adminActionLabel(log.action)}
                </p>
                <AuditTarget log={log} />
              </div>
              <div>
                <p className="text-sm text-slate-500">执行者</p>
                <p className="mt-1 font-mono text-xs text-ink-800">
                  {log.actor}
                </p>
              </div>
              <div className="flex items-center justify-between gap-4 md:block md:text-right">
                <p className="mt-1 break-all font-mono text-xs text-slate-500">
                  IP：{log.ipAddress ?? '未记录'}
                </p>
                <p className="mt-1 font-mono text-xs text-slate-500">
                  {formatDateTime(log.createdAt)}
                </p>
              </div>
            </article>
          ))}
        </DataPanel>
      )}
      {auditLogs.data && <Pagination label="审计日志分页" page={page} pageSize={auditLogs.data.pageSize} total={auditLogs.data.total} busy={auditLogs.isFetching} onChange={setPage} />}
    </>
  );
}
