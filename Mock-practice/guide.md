# คู่มือพาทำ Mock Test ภาคปฏิบัติ INT161 — Product CRUD

เปิด [โจทย์ภาคปฏิบัติ](mock-test.md) ควบคู่กัน ใช้คำใบ้ต้นแต่ละขั้นลองเขียนก่อน แล้วค่อยเทียบกับโค้ดตัวอย่างเมื่อพร้อม

ถ้าทำ GET รายการและรายละเอียดได้แล้ว ให้เริ่มที่ [schema สำหรับ POST และ PUT](#write-validation) ต่อด้วย [service สำหรับเพิ่ม แก้ และลบ](#write-service) แล้วเติม [route ทั้งสามตัว](#routes-and-errors) ในไฟล์เดิม

## เตรียมฐานและรัน starter

ถ้ามี MySQL สำหรับซ้อมอยู่แล้ว ให้รัน [seed.sql](seed.sql) ด้วยบัญชีที่สร้างฐานและตารางได้ แล้วเช็กว่า `SELECT COUNT(*) FROM int161_mock.products;` ได้ `10` ใช้ค่า host, port, ชื่อผู้ใช้ และรหัสผ่านของ MySQL ที่คุณตั้งไว้จริงใน `.env`

### Docker MySQL

ถ้ายังไม่มี MySQL ให้เปิด Docker Desktop ก่อน จาก **Terminal ของ starter** วางคำสั่งด้านล่าง ถ้าย้ายโฟลเดอร์ชุดซ้อม ให้แก้พาธไฟล์ SQL ในบรรทัดแรก ชุดนี้ใช้พอร์ตเครื่อง `3307` และข้อมูลล็อกอินสำหรับฐานซ้อมในเครื่อง [คู่มือ Docker image ของ MySQL](https://hub.docker.com/_/mysql)

~~~powershell
$seedPath = (Resolve-Path -LiteralPath 'C:\Users\petom\Documents\ChatGPT\Backend Exam prepared\mock-practical-int161\seed.sql').Path
$mysqlArgs = @(
  '--detach', '--name', 'int161-mock-mysql'
  '--publish', '127.0.0.1:3307:3306'
  '--env', 'MYSQL_ROOT_PASSWORD=int161_mock_root'
  '--env', 'MYSQL_DATABASE=int161_mock'
  '--env', 'MYSQL_USER=int161_mock'
  '--env', 'MYSQL_PASSWORD=int161_mock_pwd'
  '--mount', "type=bind,source=$seedPath,target=/docker-entrypoint-initdb.d/01-seed.sql,readonly"
  'mysql:8.4'
)
docker run @mysqlArgs
~~~

เมื่อเริ่มฐานเสร็จ ให้เช็กจำนวนสินค้าโดยรันคำสั่งนี้ แล้วพิมพ์รหัสผ่าน `int161_mock_pwd` ที่ prompt ถ้าสร้าง container นี้ไว้แล้วและปิดอยู่ ให้ใช้ `docker start int161-mock-mysql` เพื่อเปิดอีกครั้ง

~~~powershell
docker exec -it int161-mock-mysql mysql -h 127.0.0.1 -u int161_mock -p -e "SELECT COUNT(*) FROM int161_mock.products"
~~~

สำหรับ Docker ตามตัวอย่าง ตั้ง `.env` ใน starter ให้มีค่าเหล่านี้อย่างละหนึ่งบรรทัด

~~~dotenv
DATABASE_URL="mysql://int161_mock:int161_mock_pwd@127.0.0.1:3307/int161_mock"
DB_HOST=127.0.0.1
DB_PORT=3307
DB_USER=int161_mock
DB_PASSWORD=int161_mock_pwd
DB_NAME=int161_mock
~~~

เพิ่มโมเดลและการตั้งค่า generator จาก [หน้าโจทย์](mock-test.md) แล้วรันจากโฟลเดอร์ที่มี `package.json` ไฟล์ `src/generated/prisma/client.ts` คือ client ที่ `src/configs/prisma-client.js` import อยู่ [คู่มือ Prisma Client generator](https://www.prisma.io/docs/orm/v7/prisma-schema/overview/generators)

~~~powershell
npm.cmd ci
npx.cmd prisma generate --config .\prisma7.config.ts
~~~

## Read validation

ลองตอบก่อนว่า input จาก URL `?page=2&limit=5` เข้ามาเป็นชนิดอะไร และ service ควรได้ชนิดอะไร เปิด `src/schemas/common-schema.js` แล้วหา helper สำหรับ pagination กับรหัสแบรนด์ จากนั้นสร้าง `src/schemas/mock-product-query.js`

~~~js
import { z } from 'zod'
import { capitalText, paginationFields, text } from './common-schema.js'

export const mockProductQuerySchema = z.strictObject({
  ...paginationFields,
  name: text(50).optional(),
  color: text(30).optional(),
  brandCode: capitalText.optional(),
})
~~~

`paginationFields` แปลง string เป็นตัวเลขและใส่ค่า default ให้ `page` กับ `limit` ส่วน `validate` เก็บค่าที่ parse แล้วใน `res.locals.input` สำหรับ `:id` ใช้ `idParamsSchema` เดิมซึ่งแปลงเป็น `BigInt`

## Read service

ลองเขียน `where` บนกระดาษจาก `name=Desk&color=black&brandCode=AUR` ก่อน แล้วไล่ว่าทำไมหน้า 2 ขนาด 2 ต้องเริ่มที่ผลลำดับที่ 3 ลองทายด้วยว่า `count` ควรได้เท่าไรแม้หน้าปัจจุบันจะส่งคืนเพียง 2 แถว

สร้าง `src/services/product-service.js` ใช้ `where` ชุดเดียวกันกับ `findMany` และ `count` ส่วน `select` ระบุ field ที่จะส่งกลับ ใช้ `brand.is` สำหรับกรองสินค้าจากฟิลด์ของแบรนด์ที่สัมพันธ์กัน [คู่มือ relation queries ของ Prisma](https://www.prisma.io/docs/orm/v7/prisma-client/queries/relation-queries)

~~~js
import { prisma } from '../configs/prisma-client.js'

const productSelect = {
  id: true,
  name: true,
  color: true,
  brand: { select: { code: true, name: true } },
}

export async function listProducts({ page, limit, name, color, brandCode }) {
  const where = {}

  if (name !== undefined) where.name = { contains: name }
  if (color !== undefined) where.color = color
  if (brandCode !== undefined) where.brand = { is: { code: brandCode } }

  const [data, totalItems] = await Promise.all([
    prisma.product.findMany({
      where,
      orderBy: { id: 'asc' },
      skip: (page - 1) * limit,
      take: limit,
      select: productSelect,
    }),
    prisma.product.count({ where }),
  ])

  return { data, pagination: { page, size: limit, totalItems } }
}

export function findProduct(id) {
  return prisma.product.findUniqueOrThrow({
    where: { id },
    select: productSelect,
  })
}
~~~

ตัวอย่างนี้ให้ Prisma ส่ง `P2025` เมื่อ `findUniqueOrThrow` หาไม่พบ จากนั้น exception handler ที่ starter ให้มาจะแปลงเป็น `404 NOT_FOUND` [Prisma Client API](https://www.prisma.io/docs/orm/v7/reference/prisma-client-reference#finduniqueorthrow)

## Write validation

ลองแยกก่อนว่า POST กับ PUT เอา ID จากตำแหน่งไหน POST ต้องมี `id` ใน body เพราะ model `Product.id` ไม่มีค่า auto-increment ส่วน PUT ใช้ `params.id` เลือกสินค้าที่จะแก้ และต้องมี `name`, `color` กับ `brandId` ครบ

สร้าง `src/schemas/product-write-schema.js` โดยใช้กฎร่วมจาก `common-schema.js`

~~~js
import { z } from 'zod'
import { idSchema, text } from './common-schema.js'

export const replaceProductBody = z.strictObject({
  name: text(150),
  color: text(30),
  brandId: idSchema,
})

export const createProductBody = replaceProductBody.extend({
  id: idSchema,
})
~~~

`.extend()` สร้าง schema สำหรับ Create ที่รับ `id` เพิ่ม ส่วน schema สำหรับ PUT ยังเป็นแบบ strict จึงตรวจเจอเมื่อส่ง `id` ใน body `text(...)` ตัดช่องว่างก่อนตรวจความยาว และ `idSchema` แปลง ID เป็น `BigInt` ตาม model

## Write service

เพิ่มสามฟังก์ชันนี้ท้าย `src/services/product-service.js` ลองทายก่อนว่าแต่ละคำสั่งต้องใช้ `data`, `where` หรือทั้งสองอย่าง

~~~js
export function createProduct(data) {
  return prisma.product.create({
    data,
    select: productSelect,
  })
}

export function replaceProduct(id, data) {
  return prisma.product.update({
    where: { id },
    data,
    select: productSelect,
  })
}

export function deleteProduct(id) {
  return prisma.product.delete({
    where: { id },
    select: { id: true },
  })
}
~~~

| วิธี | เหตุผล |
| --- | --- |
| `create({ data })` | สร้างแถวใหม่จาก body ที่ตรวจแล้ว ส่ง `brandId` ให้ฐานตรวจ foreign key และใช้ `productSelect` ให้ response มี `brand.code` กับ `brand.name` |
| `update({ where: { id }, data })` | ระบุแถวด้วย ID จาก URL แล้วแทนค่าทั้งสาม field ด้วย body ที่ตรวจแล้ว ถ้าแถวหาย Prisma จะส่ง `P2025` |
| `delete({ where: { id } })` | ลบแถวที่ตรงกับ primary key และส่ง `P2025` เมื่อไม่พบ ใช้ `select: { id: true }` เพราะ handler ใช้เพียงผลว่าสั่งลบสำเร็จ |

ให้ฐานเป็นผู้บังคับว่า ID ต้องไม่ซ้ำและแบรนด์ต้องมีจริง Prisma ส่ง `P2002` เมื่อ ID ซ้ำ หรือ `P2003` เมื่อขัด foreign key จากนั้น `errorHandler` ของ starter แปลงเป็น `409` พร้อม code ของแต่ละกรณี [Prisma CRUD](https://www.prisma.io/docs/orm/v7/prisma-client/queries/crud) · [Prisma Error Reference](https://www.prisma.io/docs/orm/v7/reference/error-reference)

## Routes and errors

ใน `src/routes/product-route.js` ให้แทน handler ตัวอย่างของ `POST`, `PUT` และ `DELETE` ด้วยสามตัวด้านล่าง ถ้าต้องการเทียบไฟล์เต็ม นี่คือ router ที่รวม GET เดิมไว้ด้วย

~~~js
import express from 'express'
import { apiResponse } from './api-response.js'
import { requireJson, validate } from '../middlewares/validate.js'
import { idParamsSchema } from '../schemas/common-schema.js'
import { mockProductQuerySchema } from '../schemas/mock-product-query.js'
import { createProductBody, replaceProductBody } from '../schemas/product-write-schema.js'
import {
  createProduct, deleteProduct, findProduct, listProducts, replaceProduct,
} from '../services/product-service.js'

const router = express.Router()

router.get('/', validate({ query: mockProductQuerySchema }), async (_req, res) => {
  const { data, pagination } = await listProducts(res.locals.input.query)
  return apiResponse(res, data, pagination)
})

router.get('/:id', validate({ params: idParamsSchema }), async (_req, res) => {
  const product = await findProduct(res.locals.input.params.id)
  return apiResponse(res, product)
})

router.post('/', requireJson, validate({ body: createProductBody }), async (_req, res) => {
  const product = await createProduct(res.locals.input.body)
  return apiResponse(res, product, null, 201)
})

router.put('/:id', requireJson, validate({
  params: idParamsSchema,
  body: replaceProductBody,
}), async (_req, res) => {
  const { params, body } = res.locals.input
  const product = await replaceProduct(params.id, body)
  return apiResponse(res, product)
})

router.delete('/:id', validate({ params: idParamsSchema }), async (_req, res) => {
  await deleteProduct(res.locals.input.params.id)
  return res.status(204).end()
})

export default router
~~~

`requireJson` ตรวจ media type เฉพาะ POST และ PUT ส่วน `validate({ params, body })` ของ PUT จะเติมทั้งสองตำแหน่งไว้ใน `res.locals.input` หลังผ่านแล้ว ใช้ `params.id` เป็นตัวเลือก record และ `body` เป็นค่าที่แก้ ตัว DELETE ต้อง `await` ให้ลบสำเร็จก่อนส่ง `204` ผ่าน `.end()`

ใน `src/app-for-6812346789.js` เพิ่ม import ด้านบน

~~~js
import productRouter from './routes/product-route.js'
import { errorHandler } from './middlewares/error-handler.js'
~~~

ใน app ให้ `app.use(express.json())` ทำงานก่อน mount router เพื่อให้ POST กับ PUT อ่าน `req.body` ได้ ตรวจให้มีการ mount router และ exception handler ดังนี้อย่างละหนึ่งครั้ง ก่อน `app.listen(...)` ตัว handler ต้องอยู่หลัง router เพื่อรับ error จาก async handler ใน Express 5 [คู่มือ Error Handling ของ Express](https://expressjs.com/en/guide/error-handling.html)

~~~js
app.use('/api/products', productRouter)
app.use(errorHandler)
~~~

เก็บ JSON replacer เดิมไว้เพื่อส่ง `BigInt` เป็น string เปิด `src/routes/api-response.js` แล้วเช็กเงื่อนไข `hasNextPage` ของ helper เดิม ลองเทียบหน้าที่ 1 และ 2 เมื่อมีทั้งหมด 2 หน้า เงื่อนไขที่ถูกต้องคือ

~~~js
hasNextPage: page < totalPages,
~~~

## Run the checks

~~~powershell
node .\src\app-for-6812346789.js
~~~

เปิด [checks.http ฉบับ CRUD](<C:/Users/petom/Downloads/final-exam-for-6812346789/final-exam-for-6812346789/checks.http>) จากโปรเจกต์ใน Downloads แล้วรันทีละ request หรือเลือก **Run All Requests in File** เมื่อเขียนครบทุก route ผลจะแสดงในแท็บ Tests ค่า `baseUrl` อยู่ด้านบนของไฟล์ [คู่มือ HTTP Client ของ WebStorm](https://www.jetbrains.com/help/webstorm/http-client-in-product-code-editor.html)

| เคส | ตรวจอะไร |
| --- | --- |
| 01–16 | GET รายการ, filter, pagination, relations, รายละเอียด และ error จาก query หรือ ID |
| 17–22 | POST ตรวจ body และ media type, foreign key, สร้างสินค้าชั่วคราว, GET ยืนยัน และ ID ซ้ำ |
| 23–27 | PUT ตรวจ field ที่บังคับและ ID ใน body, foreign key, แก้ข้อมูล แล้ว GET ยืนยันว่าเปลี่ยนในฐาน |
| 28–32 | DELETE ตรวจ ID, ลบจริงและ response ว่าง, GET/PUT หลังลบ และลบซ้ำ |

เคส 20 สร้าง ID ชั่วคราวและเก็บใน `int161CrudId` ใช้ต่อในเคสที่อ้างสินค้าตัวเดียวกัน เคส 29 ลบสินค้านี้ออก ให้รันในฐานซ้อม `int161_mock` ที่มีสินค้า seed 10 รายการ หากหยุดกลางทางหลังสร้าง ให้รันเคส 29 ก่อนเริ่มรอบใหม่ เพื่อให้เคส GET ที่ตรวจจำนวนรวมยังใช้ข้อมูลตั้งต้นได้

ถ้าเคส 20 ล้มเหลวหลังส่ง request และยังไม่มี `int161CrudId` ให้ดู ID จาก request ที่ WebStorm ส่งจริงในแท็บ Services แล้วตรวจด้วย GET หากพบสินค้าชั่วคราวของรอบนั้น ให้ลบ ID นั้นก่อนเริ่มรอบใหม่

| อาการ | จุดที่ตรวจ |
| --- | --- |
| ได้ `Cannot GET /api/products` | ตรวจบรรทัด `app.use('/api/products', productRouter)` และ restart server |
| หา `generated/prisma/client.ts` ไม่เจอ | เช็กโมเดลและรัน `prisma generate` ด้วย `--config .\prisma7.config.ts` |
| Prisma query เชื่อมฐานไม่ได้ | เช็กว่าฐานพร้อมใช้งาน และ `DB_*` ของ adapter ตรงกับฐานซ้อม |
| ค่า `total` มากกว่าที่คาด | เช็กว่า `count` ได้ `where` ชุดเดียวกับ `findMany` |
| `hasNextPage` สลับค่า | เช็กเครื่องหมายเปรียบเทียบใน `api-response.js` |
| `/api/products/999` ตอบ HTML | เช็กว่า `app.use(errorHandler)` อยู่หลัง router และไฟล์ `product-route.js` ใช้ `await` |
| POST หรือ PUT ได้ `415` | ตรวจ `Content-Type: application/json` ใน request |
| PUT ขาด field แล้วผ่าน | เช็กว่า route ใช้ `replaceProductBody` ที่บังคับครบทุก field |
| DELETE ตอบ `204` แต่ GET ยังหาเจอ | เช็กว่า `deleteProduct` ใช้ `prisma.product.delete` และ route รอด้วย `await` ก่อนจบ |

หลังตรวจ ให้จดว่าค่า ID ของแต่ละ route มาจากตำแหน่งไหน และยกตัวอย่างแยก `400` จาก Zod, `404` เมื่อไม่เจอ record และ `409` เมื่อฐานปฏิเสธเพราะ constraint
