/** Lỗi gửi về điện thoại: `code` để app xử lý, `message` tiếng Việt để hiện cho Owner. */
export class RemoteError extends Error {
  constructor(
    readonly code: RemoteErrorCode,
    message: string,
    readonly status = 400,
  ) {
    super(message);
    this.name = 'RemoteError';
  }
}

export type RemoteErrorCode =
  | 'BAD_REQUEST'
  | 'BAD_SIGNATURE'
  | 'UNKNOWN_DEVICE'
  | 'STALE'
  | 'REPLAY'
  | 'PAIRING_CLOSED'
  | 'RATE_LIMITED'
  | 'NOTICES_OFF'
  | 'MEMORY_OFF'
  | 'MEMORY_OTHER'
  | 'UNKNOWN_ACTION'
  | 'BUSY'
  | 'NOTHING_TO_CANCEL'
  | 'UNSUPPORTED_OS'
  | 'NOT_INSTALLED'
  | 'NEEDS_ADMIN'
  | 'READ_FAILED'
  | 'COMMAND_FAILED'
  | 'JOBS_OFF'
  | 'JOB_NOT_FOUND'
  | 'JOB_STATE';
