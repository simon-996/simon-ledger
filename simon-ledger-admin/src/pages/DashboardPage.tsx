import {
  BookOpen,
  CloudWarning,
  Gauge,
  Users,
  WarningCircle,
} from '@phosphor-icons/react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { useState } from 'react';

import { ErrorState, LoadingState } from '../components/AsyncState';
import { AuditTarget } from '../components/AuditTarget';
import { DataPanel } from '../components/DataPanel';
import { MetricCard } from '../components/MetricCard';
import { PageHeader } from '../components/PageHeader';
import { StatusPill } from '../components/StatusPill';
import { adminGet, adminRequest } from '../lib/api';
import { adminActionLabel, formatDateTime, healthLabel, healthTone } from '../lib/format';
import type {
  AdminAiUsageResp,
  AdminAuditLogResp,
  AdminSystemHealthResp,
  DashboardSummary,
  PageResponse,
} from '../lib/types';

export function DashboardPage() {
  const dashboard = useQuery({
    queryKey: ['admin-dashboard'],
    queryFn: () => adminGet<DashboardSummary>('/api/admin/dashboard'),
  });
  const auditLogs = useQuery({
    queryKey: ['admin-audit-logs', 'dashboard'],
    queryFn: () =>
      adminGet<PageResponse<AdminAuditLogResp>>('/api/admin/audit-logs', {
        page: 1,
        pageSize: 5,
      }),
  });
  const health = useQuery({
    queryKey: ['admin-system-health', 'dashboard'],
    queryFn: () =>
      adminGet<AdminSystemHealthResp>('/api/admin/system/health'),
  });
  const aiUsage = useQuery({
    queryKey: ['admin-ai-usage', 'dashboard'],
    queryFn: () => adminGet<AdminAiUsageResp>('/api/admin/ai-usage'),
  });

  if (dashboard.isLoading) {
    return <LoadingState title="正在加载后台总览" />;
  }

  if (dashboard.isError) {
    return (
      <ErrorState
        title="总览加载失败"
        message={dashboard.error.message}
      />
    );
  }

  const summary = dashboard.data;
  if (!summary) {
    return <LoadingState title="正在加载后台总览" />;
  }

  return (
    <>
      <PageHeader
        title="运营总览"
        description="用户、账本、变更和系统健康汇总，用于快速判断后台需要优先排查的范围。"
      />

      <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
        <MetricCard
          title="注册用户"
          value={String(summary.userCount)}
          helper="未软删除用户总数"
          icon={Users}
        />
        <MetricCard
          title="云端账本"
          value={String(summary.ledgerCount)}
          helper="未软删除账本总数"
          icon={BookOpen}
        />
        <MetricCard
          title="最近变更"
          value={String(summary.recentChangeCount)}
          helper="近 7 天变更日志"
          icon={CloudWarning}
        />
        <MetricCard
          title="禁用用户"
          value={String(summary.disabledUserCount)}
          helper="需要关注的账号状态"
          icon={WarningCircle}
        />
      </div>

      <div className="mt-6 grid gap-4 xl:grid-cols-[1.2fr_0.8fr]">
        <DataPanel title="最近审计事件">
          {auditLogs.isLoading && (
            <div className="px-5 py-4 text-sm text-slate-500">正在加载</div>
          )}
          {auditLogs.isError && (
            <div className="px-5 py-4 text-sm text-rose-600">
              {auditLogs.error.message}
            </div>
          )}
          {auditLogs.data?.records.map((log) => (
            <div
              key={log.uuid}
              className="grid gap-2 px-5 py-4 sm:grid-cols-[1fr_auto] sm:items-center"
            >
              <div>
                <p className="text-sm font-medium text-ink-950">
                  {adminActionLabel(log.action)}
                </p>
                <p className="mt-1 text-sm text-slate-500">{log.actor}</p>
                <AuditTarget log={log} />
              </div>
              <div className="text-right">
                <p className="font-mono text-xs text-slate-500">
                  {log.ipAddress ?? '未记录 IP'}
                </p>
                <p className="font-mono text-xs text-slate-500">
                  {formatDateTime(log.createdAt)}
                </p>
              </div>
            </div>
          ))}
        </DataPanel>

        <DataPanel title="系统健康">
          {health.isLoading && <LoadingState title="正在加载系统健康" />}
          {health.isError && <ErrorState title="系统健康加载失败" message={health.error.message} />}
          {health.data?.items.map((item) => (
            <div
              key={item.name}
              className="flex items-center justify-between gap-4 px-5 py-4"
            >
              <div>
                <p className="text-sm font-medium text-ink-950">{item.name}</p>
                <p className="mt-1 text-sm text-slate-500">{item.detail}</p>
              </div>
              <div className="text-right">
                <StatusPill
                  tone={healthTone(item.status)}
                >
                  {healthLabel(item.status)}
                </StatusPill>
                <p className="mt-2 font-mono text-xs text-slate-500">
                  {item.latency}
                </p>
              </div>
            </div>
          ))}
        </DataPanel>
      </div>

      <div className="mt-6">
        <DataPanel title="AI 服务用量与熔断">
          {aiUsage.isLoading && (
            <div className="px-5 py-4 text-sm text-slate-500">正在加载 AI 用量</div>
          )}
          {aiUsage.isError && (
            <div className="px-5 py-4 text-sm text-rose-600">
              AI 用量加载失败：{aiUsage.error.message}
            </div>
          )}
          {aiUsage.data && <AiUsagePanel usage={aiUsage.data} />}
        </DataPanel>
      </div>
    </>
  );
}

function AiUsagePanel({ usage }: { usage: AdminAiUsageResp }) {
  const queryClient = useQueryClient();
  const topUsers = Array.isArray(usage.topUsers) ? usage.topUsers : [];
  const [confirming, setConfirming] = useState(false);
  const killSwitch = useMutation({
    mutationFn: (enabled: boolean) =>
      adminRequest<void>('/api/admin/ai-config/kill-switch', {
        method: 'PUT',
        body: JSON.stringify({ enabled }),
      }),
    onSuccess: async () => {
      setConfirming(false);
      await Promise.all([
        queryClient.invalidateQueries({ queryKey: ['admin-ai-usage'] }),
        queryClient.invalidateQueries({ queryKey: ['admin-audit-logs'] }),
      ]);
    },
  });

  return (
    <div className="px-5 py-5">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <div className="flex items-center gap-2">
            <Gauge size={18} className="text-ledger-600" />
            <p className="text-sm font-semibold text-ink-950">今日全局用量</p>
          </div>
          <p className="mt-1 text-xs text-slate-500">
            AI 白名单 {usage.aiEnabledUserCount} 人 · 单用户每日上限{' '}
            {usage.userDailyLimit} 次
          </p>
        </div>
        <StatusPill tone={usage.killSwitchEnabled ? 'danger' : 'success'}>
          {usage.killSwitchEnabled ? '全局熔断中' : '运行中'}
        </StatusPill>
      </div>

      <div className="mt-5 grid gap-4 md:grid-cols-2">
        <UsageBar label="文字解析" used={usage.parseUsed} limit={usage.parseLimit} />
        <UsageBar label="语音转写" used={usage.transcribeUsed} limit={usage.transcribeLimit} />
      </div>

      <div className="mt-5 grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
        <MetricCard
          title="解析成功率"
          value={formatPercent(usage.parseSuccessRate)}
          helper={`成功 ${usage.parseSuccessCount ?? 0} · 失败 ${usage.parseFailureCount ?? 0}`}
          icon={Gauge}
        />
        <MetricCard
          title="草稿修改率"
          value={formatPercent(usage.editRate)}
          helper={`确认 ${usage.confirmedDraftCount ?? 0} · 修改 ${usage.editedDraftCount ?? 0}`}
          icon={Users}
        />
        <MetricCard
          title="平均延迟"
          value={`${Math.round(usage.avgLatencyMs ?? 0)} ms`}
          helper="单次解析耗时"
          icon={BookOpen}
        />
        <MetricCard
          title="今日 Token"
          value={(usage.totalTokens ?? 0).toLocaleString('zh-CN')}
          helper="上游用量合计"
          icon={CloudWarning}
        />
      </div>

      <div className="mt-5 flex flex-wrap items-center justify-between gap-3 rounded-xl border border-slate-200 bg-slate-50 px-4 py-3">
        <div>
          <p className="text-sm font-semibold text-ink-950">
            {usage.killSwitchEnabled ? 'AI 已停止对外服务' : '异常刷量时立即熔断'}
          </p>
          <p className="mt-1 text-xs text-slate-500">
            熔断后所有文字与语音 AI 请求都会返回“AI 记账临时维护中”，不会继续消耗上游额度。
          </p>
        </div>
        <button
          type="button"
          disabled={killSwitch.isPending}
          onClick={() => setConfirming(true)}
          className={
            usage.killSwitchEnabled
              ? 'min-h-11 rounded-xl bg-emerald-600 px-4 text-sm font-semibold text-white disabled:opacity-50'
              : 'min-h-11 rounded-xl bg-rose-600 px-4 text-sm font-semibold text-white disabled:opacity-50'
          }
        >
          {killSwitch.isPending
            ? '处理中…'
            : usage.killSwitchEnabled
              ? '恢复 AI 服务'
              : '一键全局熔断'}
        </button>
      </div>
      {killSwitch.isError && (
        <p role="alert" className="mt-2 text-xs text-rose-700">
          开关更新失败：{killSwitch.error.message}
        </p>
      )}

      <div className="mt-5">
        <p className="text-sm font-semibold text-ink-950">今日活跃调用 Top 10</p>
        {topUsers.length === 0 ? (
          <p className="mt-2 text-sm text-slate-500">今天还没有 AI 调用记录。</p>
        ) : (
          <div className="mt-2 divide-y divide-slate-100 rounded-xl border border-slate-100">
            {topUsers.map((user, index) => (
              <div
                key={user.userUuid ?? `${user.nickname}-${index}`}
                className="flex flex-wrap items-center justify-between gap-2 px-3 py-2.5"
              >
                <div className="min-w-0">
                  <p className="truncate text-sm font-medium text-ink-900">
                    {index + 1}. {user.nickname}
                  </p>
                  <p className="truncate font-mono text-[11px] text-slate-500">
                    {user.account ?? user.userUuid ?? '已注销用户'}
                  </p>
                </div>
                <p className="font-mono text-xs text-slate-600">
                  解析 {user.parseCount} · 转写 {user.transcribeCount}
                </p>
              </div>
            ))}
          </div>
        )}
      </div>

      {confirming && (
        <div
          className="fixed inset-0 z-50 grid place-items-center bg-slate-950/40 p-4"
          role="dialog"
          aria-modal="true"
          aria-labelledby="ai-kill-switch-title"
        >
          <div className="w-full max-w-md rounded-2xl bg-white p-5 text-left shadow-xl">
            <h2 id="ai-kill-switch-title" className="text-base font-semibold text-ink-950">
              {usage.killSwitchEnabled ? '确认恢复 AI 服务？' : '确认立即全局熔断？'}
            </h2>
            <p className="mt-2 text-sm leading-6 text-slate-600">
              {usage.killSwitchEnabled
                ? '恢复后所有已授权用户会立刻可以继续调用 AI 记账。'
                : '熔断对全部实例和所有已授权用户立即生效，正在处理的请求之外不会继续消耗额度。'}
            </p>
            <div className="mt-5 flex justify-end gap-3">
              <button
                type="button"
                disabled={killSwitch.isPending}
                onClick={() => setConfirming(false)}
                className="min-h-11 rounded-xl border border-slate-200 px-4 text-sm text-slate-600"
              >
                取消
              </button>
              <button
                type="button"
                disabled={killSwitch.isPending}
                onClick={() => killSwitch.mutate(!usage.killSwitchEnabled)}
                className="min-h-11 rounded-xl bg-ledger-600 px-4 text-sm font-semibold text-white disabled:opacity-50"
              >
                {killSwitch.isPending ? '处理中…' : '确认'}
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}

function UsageBar({ label, used, limit }: { label: string; used: number; limit: number }) {
  const percent = limit > 0 ? Math.min(100, Math.round((used / limit) * 100)) : 0;
  return (
    <div>
      <div className="flex items-center justify-between text-sm">
        <span className="font-medium text-ink-900">{label}</span>
        <span className="font-mono text-xs text-slate-500">
          {used} / {limit}
        </span>
      </div>
      <div
        className="mt-2 h-2 overflow-hidden rounded-full bg-slate-100"
        role="progressbar"
        aria-label={`${label}今日用量`}
        aria-valuemin={0}
        aria-valuemax={limit}
        aria-valuenow={Math.min(used, limit)}
      >
        <div className="h-full rounded-full bg-ledger-500" style={{ width: `${percent}%` }} />
      </div>
    </div>
  );
}

function formatPercent(rate: number | undefined): string {
  if (rate === null || rate === undefined || Number.isNaN(rate)) return '0%';
  return `${Math.round(Math.min(1, Math.max(0, rate)) * 100)}%`;
}
