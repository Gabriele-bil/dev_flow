import { INestApplication, ValidationPipe } from '@nestjs/common';

export function configureSecurity(app: INestApplication, trustedOrigins: string[] = []): void {
  app.useSecurityHeaders();
  if (trustedOrigins.length > 0) {
    app.enableCsrfProtection({ trustedOrigins });
  }
  app.useGlobalPipes(
    new ValidationPipe({
      whitelist: true,
      forbidNonWhitelisted: true,
      transform: true,
    }),
  );
}
