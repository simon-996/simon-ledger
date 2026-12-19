export type HealthStatus = 'healthy' | 'warning' | 'down';

export type SystemHealthItem = {
  name: string;
  status: HealthStatus;
  latency: string;
  detail: string;
};

export type AdminUser = {
  uuid: string;
  account: string;
  nickname: string;
  role: string;
  status: number;
};

export type AdminToken = {
  name: string;
  value: string;
};

export type AdminLoginResult = {
  tokenName: string;
  tokenValue: string;
  user: AdminUser;
};

export type DashboardSummary = {
  userCount: number;
  ledgerCount: number;
  disabledUserCount: number;
  recentChangeCount: number;
};

export type AdminUserRecordResp = {
  uuid: string;
  nickname: string;
  account: string;
  status: number;
  aiBookkeepingEnabled: boolean;
  ledgerCount: number;
  joinedCount: number;
  createdAt: string;
  updatedAt: string;
};

export type AdminLedgerRecordResp = {
  uuid: string;
  name: string;
  owner: string;
  ownerUserUuid?: string | null;
  memberCount: number;
  personCount: number;
  transactionCount: number;
  status: string;
  updatedAt: string;
};

export type AdminAuditLogResp = {
  uuid: string;
  actor: string;
  action: string;
  target: string;
  targetUuid?: string | null;
  targetAccount?: string | null;
  previousValue?: boolean | null;
  newValue?: boolean | null;
  level: string;
  ipAddress?: string | null;
  createdAt: string;
};

export type AdminSystemHealthResp = {
  items: SystemHealthItem[];
};

export type AdminAiUsageResp = {
  parseUsed: number;
  parseLimit: number;
  transcribeUsed: number;
  transcribeLimit: number;
  userDailyLimit: number;
  aiEnabledUserCount: number;
  killSwitchEnabled: boolean;
  generatedAt: string;
  parseSuccessCount: number;
  parseFailureCount: number;
  parseSuccessRate: number;
  confirmedDraftCount: number;
  editedDraftCount: number;
  editRate: number;
  avgLatencyMs: number;
  totalTokens: number;
  topUsers: Array<{
    userUuid?: string | null;
    nickname: string;
    account?: string | null;
    parseCount: number;
    transcribeCount: number;
    totalCount: number;
  }>;
};

export type PageResponse<T> = {
  page: number;
  pageSize: number;
  total: number;
  records: T[];
};

export type DeletionSuccessor = {
  account?: string | null;
  userUuid: string;
  nickname: string;
  role: string;
};

export type DeletionLedger = {
  uuid: string;
  name: string;
  deleted: boolean;
  action: 'TRANSFER' | 'DELETE' | 'DETACH';
  activeMembers: DeletionSuccessor[];
  memberCount: number;
  personCount: number;
  transactionCount: number;
  retainedMemberCount: number;
  deletedMemberCount: number;
  retainedPersonCount: number;
  deletedPersonCount: number;
  retainedTransactionCount: number;
  deletedTransactionCount: number;
  successors: DeletionSuccessor[];
};

export type AccountDeletionPreview = {
  userUuid: string;
  nickname: string;
  account: string;
  fingerprint: string;
  ownedLedgers: DeletionLedger[];
  joinedLedgers: DeletionLedger[];
  summary: {
    ledgersToTransfer: number;
    ledgersToDelete: number;
    otherLedgers: number;
    peopleToKeep: number;
    peopleToDelete: number;
    transactionsToKeep: number;
    transactionsToDelete: number;
  };
};

export type AccountDeletionRequest = {
  fingerprint: string;
  confirmUuid: string;
  successors: Array<{ ledgerUuid: string; userUuid: string }>;
};
