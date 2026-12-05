import { OnWorkerEvent, Processor, WorkerHost } from '@nestjs/bullmq';
import { Logger } from '@nestjs/common';
import type { Job } from 'bullmq';

@Processor('__name__')
export class __Name__Processor extends WorkerHost {
  private readonly logger = new Logger(__Name__Processor.name);

  async process(job: Job): Promise<void> {
    switch (job.name) {
      case 'sync':
        this.logger.log({ jobId: job.id, name: job.name });
        return;
      default:
        throw new Error(`Unhandled job name: ${job.name}`);
    }
  }

  @OnWorkerEvent('failed')
  onFailed(job: Job, error: Error) {
    this.logger.error({ jobId: job.id, error: error.message });
  }
}
