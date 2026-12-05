import { Body, Controller, Get, Post, SerializeOptions } from '@nestjs/common';
import { ApiOperation, ApiResponse, ApiTags } from '@nestjs/swagger';
import { __Name__ResponseDto, Create__Name__Dto } from './dto/__name__.dto';
import { __Name__Service } from './__name__.service';

@ApiTags('__name__')
@Controller('__name__')
export class __Name__Controller {
  constructor(private readonly service: __Name__Service) {}

  @Get()
  @ApiOperation({ summary: 'List __name__ items' })
  @ApiResponse({ status: 200, type: [__Name__ResponseDto] })
  @SerializeOptions({ type: __Name__ResponseDto })
  findAll() {
    return this.service.findAll();
  }

  @Post()
  @ApiOperation({ summary: 'Create __name__' })
  @ApiResponse({ status: 201, type: __Name__ResponseDto })
  @SerializeOptions({ type: __Name__ResponseDto })
  create(@Body() dto: Create__Name__Dto) {
    return this.service.create(dto);
  }
}
