// @vitest-environment jsdom
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { cleanup, render, screen, waitFor } from '@testing-library/react';
import { afterEach, expect, test, vi } from 'vitest';
import { DashboardPage } from './DashboardPage';

function envelope(data: unknown, status = 200) {
  return new Response(JSON.stringify({ code: status === 200 ? 0 : 500001, message: 'ok', data }), {
    status,
    headers: { 'content-type': 'application/json' },
  });
}

function show(element: React.ReactNode) {
  render(
    <QueryClientProvider client={new QueryClient({ defaultOptions: { queries: { retry: false } } })}>
      {element}
    </QueryClientProvider>,
  );
}

function fallbackFor(url: string) {
  if (url.includes('/api/admin/audit-logs')) return Promise.resolve(envelope({ records: [], total: 0 }));
  if (url.includes('/api/admin/system/health')) return Promise.resolve(envelope({ items: [] }));
  return Promise.resolve(envelope({ userCount: 0, ledgerCount: 0, recentChangeCount: 0, disabledUserCount: 0 }));
}

afterEach(() => {
  cleanup();
  vi.unstubAllGlobals();
});

test('dashboard AI panel renders success rate, edit rate, latency and tokens', async () => {
  vi.stubGlobal('fetch', vi.fn().mockImplementation((url: string) => {
    if (url.includes('/api/admin/ai-usage')) {
      return Promise.resolve(
        envelope({
          parseUsed: 12,
          parseLimit: 30,
          transcribeUsed: 3,
          transcribeLimit: 30,
          userDailyLimit: 30,
          aiEnabledUserCount: 4,
          killSwitchEnabled: false,
          generatedAt: '2026-10-05T10:00:00',
          parseSuccessCount: 23,
          parseFailureCount: 2,
          parseSuccessRate: 0.92,
          confirmedDraftCount: 18,
          editedDraftCount: 6,
          editRate: 0.3333,
          avgLatencyMs: 480,
          totalTokens: 12345,
          topUsers: [],
        }),
      );
    }
    return fallbackFor(url);
  }));

  show(<DashboardPage />);

  await screen.findByText('解析成功率');
  expect(screen.getByText('92%')).toBeTruthy();
  expect(screen.getByText('草稿修改率')).toBeTruthy();
  expect(screen.getByText('33%')).toBeTruthy();
  expect(screen.getByText('平均延迟')).toBeTruthy();
  expect(screen.getByText('480 ms')).toBeTruthy();
  expect(screen.getByText('今日 Token')).toBeTruthy();
  expect(screen.getByText('12,345')).toBeTruthy();
});

test('missing AI metrics default to zeroed display without crashing', async () => {
  vi.stubGlobal('fetch', vi.fn().mockImplementation((url: string) => {
    if (url.includes('/api/admin/ai-usage')) return Promise.resolve(envelope({ topUsers: [] }));
    return fallbackFor(url);
  }));

  show(<DashboardPage />);

  await screen.findByText('解析成功率');
  await waitFor(() => expect(screen.getAllByText('0%').length).toBeGreaterThanOrEqual(2));
  expect(screen.getByText('0 ms')).toBeTruthy();
  expect(screen.getAllByText('0').length).toBeGreaterThanOrEqual(1);
});
