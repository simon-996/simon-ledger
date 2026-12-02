export function formatDateTime(value?: string | null) {
  if (!value) return '-';
  return value.replace('T', ' ').slice(0, 16);
}

const ACTION_LABELS: Record<string, string> = {
  login: '管理员登录',
  logout: '管理员退出',
  ai_bookkeeping_grant: '授予 AI 记账权限',
  ai_bookkeeping_revoke: '撤销 AI 记账权限',
  delete_account: '永久删除云端账号',
};

export function adminActionLabel(action: string) {
  return ACTION_LABELS[action] ?? action;
}

export function healthTone(status: string): 'success' | 'warning' | 'danger' {
  if (status === 'healthy') return 'success';
  if (status === 'warning') return 'warning';
  return 'danger';
}

export function healthLabel(status: string) {
  if (status === 'healthy') return '正常';
  if (status === 'warning') return '警告';
  return '异常';
}

