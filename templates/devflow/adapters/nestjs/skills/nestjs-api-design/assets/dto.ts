import { ApiProperty } from '@nestjs/swagger';
import { Expose } from 'class-transformer';
import { IsString, MinLength } from 'class-validator';

export class Create__Name__Dto {
  @ApiProperty()
  @IsString()
  @MinLength(2)
  name!: string;
}

export class __Name__ResponseDto {
  @ApiProperty()
  @Expose()
  id!: string;

  @ApiProperty()
  @Expose()
  name!: string;
}
