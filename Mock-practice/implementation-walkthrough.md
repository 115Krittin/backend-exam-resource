# Implementation Walkthrough — Mock CRUD ภาคปฏิบัติ INT161

อ่านคู่กับโปรเจกต์ `final-exam-for-6812346789` ใน `Downloads` ฉบับนี้อิงจากโค้ดจริงที่ต่อ **GET รายการ, GET รายละเอียด, POST, PUT และ DELETE** แล้ว ใช้ [โจทย์ Mock CRUD](mock-test.md) ดูเงื่อนไข และ [คู่มือพาทำ](guide.md) ดูโค้ดตัวอย่างแบบทีละขั้น

| อยากตามโค้ดตรงไหน | เปิดหัวข้อนี้ |
| --- | --- |
| URL เข้าไฟล์ไหนก่อน ค่าใน `res.locals.input` มาจากไหน | [ต้นทางของ request](#request-flow) |
| `brandId` เชื่อมกับ `brand` อย่างไร และเหตุใด ID เป็น string ใน JSON | [ฐานข้อมูลและ Prisma Client](#database-and-client) |
| `where`, `skip`, `take`, `count` และ `hasNextPage` | [GET รายการ](#get-list) |
| ID อยู่ใน URL แล้ว Prisma หา record อย่างไร | [GET รายละเอียด](#get-detail) |
| Schema ของ POST กับ PUT ต่างกันตรง field ไหน | [Schema สำหรับเขียนข้อมูล](#write-validation) |
| สร้าง แก้ และลบสินค้าตัวเดียวจนจบ | [POST](#post) · [PUT](#put) · [DELETE](#delete) |
| `400`, `404`, `409`, `415` หรือไฟล์ `.http` | [จัดการข้อผิดพลาด](#errors) · [รันชุดตรวจ](#checks) |

## Request flow

~~~mermaid
flowchart LR
    A["HTTP request"] --> B["app: parse JSON + mount router"]
    B --> C["route: เลือก method และ path"]
    C --> D["requireJson สำหรับ POST / PUT"]
    C -->|"GET / DELETE"| E{"validate: Zod"}
    D -->|"media type ถูก"| E
    D -->|"media type ผิด"| F["415"]
    E -->|"input ผิด"| G["400 VALIDATION_FAILED"]
    E -->|"เก็บ result.data แล้ว next()"| H["handler อ่าน res.locals.input"]
    H --> I["service เรียก Prisma + MySQL"]
    I -->|"สำเร็จ"| J["apiResponse หรือ 204"]
    I -->|"Promise reject"| K["errorHandler"]
~~~

บรรทัด 7 ของ app ให้ Express อ่าน JSON body ก่อน จากนั้นบรรทัด 21 ต่อ `productRoute` เข้ากับ prefix `/api/products` ดังนั้น `router.get('/')` และ `router.post('/')` ใช้ URL เดียวกันได้ เพราะ Express เลือกด้วยทั้ง method และ path ส่วนบรรทัด 22 วาง error handler หลัง router เพื่อรับ error จาก handler [เปิด app จริง](<C:/Users/petom/Downloads/final-exam-for-6812346789/final-exam-for-6812346789/src/app-for-6812346789.js>)

| ค่า | ได้มาจากไหน | ตัวอย่างก่อน validate |
| --- | --- | --- |
| `req.params` | ค่าที่ตรงกับตำแหน่ง `:id` ใน route | `/api/products/101` → `{ id: '101' }` |
| `req.query` | ค่าใน URL หลัง `?` แต่ละเงื่อนไขคั่นด้วย `&` | `?brandCode=AUR&color=black` → `{ brandCode: 'AUR', color: 'black' }` |
| `req.body` | JSON ที่ Express อ่านจาก body | `{ "name": "Desk Study", "color": "black", "brandId": "1" }` |
| `res` | response object ที่ Express ให้ middleware กับ handler ใช้ใน request นี้ | ตั้ง status, ส่ง JSON หรือจบ response |
| `res.locals.input` | ค่าที่ `validate.js` เก็บเองหลัง Zod parse ผ่าน | `{ params: { id: 101n }, body: { ... } }` สำหรับ PUT |

ตัวอย่าง `validate({ params: idParamsSchema, body: replaceProductBody })` เป็นการส่ง object ที่บอกว่า **ตรวจตำแหน่งไหนด้วย schema อะไร** ใน `validate.js` มี `z.object(locations)` เพื่อสร้างกฎรวม จากนั้นอ่าน `req.params` และ `req.body` ตามตำแหน่งที่ระบุ เมื่อผ่านจะตั้ง `res.locals.input = result.data` แล้วเรียก `next()` ให้ handler ใช้ `res` ตัวเดิมต่อ ข้อมูลใน `res.locals` จะออกไปหา client เมื่อ handler นำไปใส่ใน response [เปิด validate.js](<C:/Users/petom/Downloads/final-exam-for-6812346789/final-exam-for-6812346789/src/middlewares/validate.js>) · [เปิด router จริง](<C:/Users/petom/Downloads/final-exam-for-6812346789/final-exam-for-6812346789/src/routes/product-route.js>)

## Database and client

| จุดในโค้ด | ใช้ทำอะไรและเชื่อมกับส่วนไหน |
| --- | --- |
| [seed.sql](seed.sql) | สร้าง `int161_mock` โดยมี `brands` 3 แถวกับ `products` 10 แถว `products.brand_id` เป็น foreign key ไปที่ `brands.id` |
| `model Product` กับ `@@map("products")` | Service ใช้ `prisma.product` ส่วน Prisma จับคู่ให้กับตาราง `products` ใน MySQL |
| `id BigInt @id` | ระบุ primary key ที่ใช้กับ `findUniqueOrThrow`, `update` และ `delete` ฐานซ้อมให้ผู้สร้างระบุ ID เอง จึงมี `id` ใน schema ของ POST |
| `brandId BigInt @map("brand_id")` | Field scalar ที่ POST และ PUT ส่งเข้า Prisma เพื่อเลือกแบรนด์ |
| `brand Brand @relation(fields: [brandId], references: [id])` | ผูก `Product.brandId → Brand.id` ทำให้ service กรองด้วย `where.brand.is` และเลือก relation ด้วย `select.brand` ได้ |
| `Brand.products Product[]` | ขากลับของ relation หนึ่งแบรนด์มีสินค้าได้หลายชิ้น |
| `Brand.code @unique` | บังคับไม่ให้รหัสแบรนด์ซ้ำ ตัวกรอง URL ใช้ค่ารหัสนี้ เช่น `AUR` |
| `@@index([brandId], ...)` | จับคู่กับ index ที่ SQL สร้างบน foreign key |
| `onDelete: Restrict` / `onUpdate: Cascade` | Foreign key กำหนดพฤติกรรมเมื่อมีคำสั่งแก้หรือลบ ID ของแบรนด์ที่สินค้าอ้างอยู่ |

`prisma7.config.ts` ให้ CLI รู้ตำแหน่ง schema และ `DATABASE_URL` ส่วน `prisma-client.js` เป็นตัวสร้าง Client ที่ service ใช้ตอนแอปรัน โดยอ่าน `DB_*` และ import Client ที่ `prisma generate` สร้างไว้ใน `src/generated/prisma/client.ts` [เปิด Prisma schema](<C:/Users/petom/Downloads/final-exam-for-6812346789/final-exam-for-6812346789/prisma/schema.prisma>) · [เปิด Prisma config](<C:/Users/petom/Downloads/final-exam-for-6812346789/final-exam-for-6812346789/prisma7.config.ts>) · [เปิด adapter ที่แอปใช้](<C:/Users/petom/Downloads/final-exam-for-6812346789/final-exam-for-6812346789/src/configs/prisma-client.js>)

ใน service ตัว `productSelect` กำหนดข้อมูลขาออกของ GET, POST และ PUT ให้มี `id`, `name`, `color` และ `brand: { code, name }` ตัว `brandId` ใช้ตอนเขียนและเชื่อมความสัมพันธ์ ส่วน `brand` ใน response มาจาก nested `select` ตอนอ่านผล เมื่อส่ง JSON ตัว replacer ใน app แปลง `BigInt` เช่น `101n` ให้เป็น `"101"` [เปิด service](<C:/Users/petom/Downloads/final-exam-for-6812346789/final-exam-for-6812346789/src/services/product-service.js>)

## GET list

**`router.get('/')` บรรทัด 13 → `listProducts(query)` บรรทัด 10**

ถ้าเรียก `GET /api/products/` ตรง ๆ Express ให้ `req.query = {}` จากนั้น `mockProductQuerySchema` ใช้ `paginationFields` เติม `page: 1`, `limit: 10` ส่วน filter ทั้งสามเป็น optional จึงถูกละไว้ ผลคือ `where = {}`, `skip = 0` และ `take = 10`

ถ้าเรียก `GET /api/products/?brandCode=AUR&color=black&page=2&limit=2` จะไล่ค่าได้ดังนี้

| ขั้น | ค่าที่ได้และเหตุผล |
| --- | --- |
| `req.query` | `{ brandCode: 'AUR', color: 'black', page: '2', limit: '2' }` จาก URL |
| `res.locals.input.query` | Zod ให้ `page: 2` และ `limit: 2` เป็นตัวเลข String filter ผ่านตามกฎจึงพร้อมใช้ |
| `where` ใน `listProducts` | `{ color: 'black', brand: { is: { code: 'AUR' } } }` ทุกเงื่อนไขต้องผ่าน |
| `findMany` | เรียง `id: 'asc'` แล้วข้าม `(2 - 1) * 2 = 2` แถว และดึงสูงสุด `2` แถว |
| `count({ where })` | นับรายการตรง filter ทั้งหมด ใน fixture คือ `[1, 2, 5, 6, 10]` จึงได้ `5` |
| `apiResponse` | `data` ได้ `["5", "6"]` ตาม ID, `total = 5`, `totalPages = 3`, `hasNextPage = true` และ `hasPrevPage = true` |

`findMany` ใช้ `skip` กับ `take` เพราะต้องคืนหนึ่งหน้า ส่วน `count` ใช้เพียง `where` เดียวกันเพื่อคงจำนวนรวมของทุกหน้าที่ผ่าน filter ถ้าเพิ่ม `&name=Desk` จะตัด `Travel Hub` ออก เหลือ `[1, 2, 6, 10]` ทำให้หน้า 2 ได้ `["6", "10"]`, `total = 4` และ `hasNextPage = false`

[Query schema บรรทัด 72](<C:/Users/petom/Downloads/final-exam-for-6812346789/final-exam-for-6812346789/src/schemas/mock-product-query.js>) · [Service ที่สร้าง where](<C:/Users/petom/Downloads/final-exam-for-6812346789/final-exam-for-6812346789/src/services/product-service.js>) · [Response helper ที่คำนวณจำนวนหน้า](<C:/Users/petom/Downloads/final-exam-for-6812346789/final-exam-for-6812346789/src/routes/api-response.js>)

## GET detail

**`router.get('/:id')` บรรทัด 18 → `findProduct(id)` บรรทัด 31**

`GET /api/products/1` ให้ `req.params.id = '1'` แล้ว `idParamsSchema` แปลงเป็น `1n` Handler ส่งค่านี้ให้ `findUniqueOrThrow({ where: { id }, select: productSelect })` เพราะ `id` เป็น primary key เมื่อได้สินค้าจะส่ง `apiResponse(res, product)` จึงได้ JSON แบบรายละเอียดและไม่มี object `pagination`

ในข้อมูลซ้อม ID `1` คือ `Desk Lamp` พร้อม `brand: { code: 'AUR', name: 'Aurora' }` ถ้า path เป็น `abc` จะหยุดที่ Zod ส่วน `999` มีรูปแบบผ่านแล้วจึงเข้า Prisma เมื่อหาไม่เจอ `findUniqueOrThrow` โยน `P2025` ซึ่งถูกแปลงเป็น `404 NOT_FOUND` [เปิด idSchema และ idParamsSchema](<C:/Users/petom/Downloads/final-exam-for-6812346789/final-exam-for-6812346789/src/schemas/common-schema.js>)

## Write validation

ไฟล์ `product-write-schema.js` กำหนดกฎกลางสำหรับ field ที่เปลี่ยนได้ แล้วใช้ `.extend()` เพิ่ม `id` เฉพาะ schema ของ POST

~~~js
export const replaceProductBody = z.strictObject({
  name: text(150),
  color: text(30),
  brandId: idSchema,
})

export const createProductBody = replaceProductBody.extend({ id: idSchema })
~~~

| ตัวที่เพิ่ม | เหตุผลและจุดที่ใช้ |
| --- | --- |
| `z.strictObject` | API กำหนดชื่อ field ชัดเจน ถ้า client ส่ง key เกินจะได้ validation error |
| `text(150)` กับ `text(30)` | Zod ตัดช่องว่างหัวท้าย แล้วเช็กว่าค่าไม่ว่างและยาวไม่เกินขนาดที่ model เก็บ |
| `brandId: idSchema` | แปลง ID แบรนด์เป็น `BigInt` ก่อนให้ Prisma ใช้เขียน FK |
| `.extend({ id: idSchema })` | ให้ POST ใช้ ID จาก body ตาม model ที่กำหนด ID เอง |
| `validate({ params, body })` บน PUT | ตรวจ ID จาก path และข้อมูลที่จะเขียนจาก body ในรอบเดียว เมื่อผ่านจึงมีทั้งสอง key ใน `res.locals.input` |
| `requireJson` | ตรวจ media type ของ POST และ PUT ก่อน Zod ถ้าไม่รองรับตอบ `415` |

[เปิด product-write-schema.js](<C:/Users/petom/Downloads/final-exam-for-6812346789/final-exam-for-6812346789/src/schemas/product-write-schema.js>)

## POST

**`router.post('/')` บรรทัด 23 → `createProduct(data)` บรรทัด 38**

สมมติ ID `101` ว่างในฐานซ้อม ส่ง `POST /api/products` พร้อม `Content-Type: application/json` และ body นี้

~~~json
{ "id": "101", "name": "  Desk Study  ", "color": "black", "brandId": "1" }
~~~

1. หลัง Zod ตรวจแล้ว `res.locals.input.body` มี `id: 101n`, `brandId: 1n` และ `name: 'Desk Study'` ที่ตัดช่องว่าง
2. `createProduct(body)` ส่งข้อมูลให้ `prisma.product.create({ data, select: productSelect })` ฐานสร้างแถวสินค้าและผูกไปยังแบรนด์ ID `1`
3. `apiResponse(res, product, null, 201)` ใช้ `null` ในพารามิเตอร์ตัวที่สามเพื่อเลือก response แบบสินค้าหนึ่งรายการ แล้วกำหนดสถานะ `201` ในพารามิเตอร์ตัวที่สี่

~~~json
{
  "success": true,
  "data": {
    "id": "101",
    "name": "Desk Study",
    "color": "black",
    "brand": { "code": "AUR", "name": "Aurora" }
  }
}
~~~

กรณีส่ง ID ที่มีอยู่ ฐานจะชน primary key จึงได้ `P2002` ส่วน `brandId: "999"` ผ่านกฎชนิดของ ID แต่ไม่ตรงกับแบรนด์จริง จึงได้ `P2003` ทั้งคู่ตอบ `409` และมี error code คนละตัว

## PUT

**`router.put('/:id')` บรรทัด 28 → `replaceProduct(id, data)` บรรทัด 45**

ส่ง `PUT /api/products/101` พร้อม `Content-Type: application/json` และ field ที่แก้ได้ครบ

~~~json
{ "name": "Desk Study Updated", "color": "white", "brandId": "2" }
~~~

- `params.id` กลายเป็น `101n` และไปอยู่ใน `where: { id }` เพื่อเลือกแถวเดิม
- `body` มี `name`, `color` และ `brandId: 2n` แล้วไปอยู่ใน `data` เพื่อแก้แถวที่เลือก
- `productSelect` อ่าน relation ฝั่งใหม่ออกมา จึงตอบ `200` พร้อม ID `"101"` และ `brand: { "code": "NOV", "name": "Nova" }` ลอง GET ID เดิมเพื่อยืนยันว่าการเปลี่ยนแปลงถูกบันทึก

ถ้าขาด `brandId` จะได้ `400` เพราะ PUT ในโจทย์นี้ต้องส่ง field ครบ ถ้าส่ง `id` มาใน body ก็ได้ `400` จาก strict schema ถ้า `101` ไม่มีในฐาน `update` จะโยน `P2025` ให้ handler ตอบ `404`

## DELETE

**`router.delete('/:id')` บรรทัด 37 → `deleteProduct(id)` บรรทัด 53**

`DELETE /api/products/101` ใช้ `validate({ params: idParamsSchema })` เพื่อแปลง ID เป็น `101n` แล้วส่งให้ `prisma.product.delete({ where: { id }, select: { id: true } })` การเลือก `id` อย่างเดียวเพียงพอ เพราะ route รอเพียงผลว่าสั่งลบสำเร็จ

~~~js
await deleteProduct(res.locals.input.params.id)
return res.status(204).end()
~~~

`await` ทำให้สถานะ `204` ถูกส่งหลัง Prisma ลบสำเร็จเท่านั้น `.end()` ปิด response แบบไม่มี JSON body หลังลบแล้ว `GET /api/products/101`, `PUT /api/products/101` ที่ส่ง body ถูกกฎ และ `DELETE` ID เดิม จะได้ `404 NOT_FOUND` ตามลำดับการทดสอบ

## Errors

| ลองส่งอะไร | หยุดที่ไหน | สถานะและ code |
| --- | --- | --- |
| `GET /api/products/?limit=51` | Zod ตรวจช่วง query | `400` · `code: "VALIDATION_FAILED"` · field `query.limit` |
| `DELETE /api/products/abc` | Zod ตรวจ params | `400` · `code: "VALIDATION_FAILED"` · field `params.id` |
| POST หรือ PUT ด้วย media type ที่ไม่รองรับ | `requireJson` | `415` · `error.code: "UNSUPPORTED_MEDIA_TYPE"` |
| GET, PUT หรือ DELETE ที่หา Product ไม่พบ | Prisma ส่ง `P2025` | `404` · `error.code: "NOT_FOUND"` |
| POST ด้วย ID สินค้าที่มีแล้ว | Prisma ส่ง `P2002` | `409` · `error.code: "UNIQUE_CONFLICT"` |
| POST/PUT ด้วย ID แบรนด์ที่ไม่มี | Prisma ส่ง `P2003` | `409` · `error.code: "RELATION_CONFLICT"` |

`validate.js` ส่ง validation error ด้วย `code` ระดับบน ส่วน `error-handler.js` ใช้ `error.code` ด้านใน App วาง `errorHandler` หลัง product routes และ route ใช้ `await` กับคำสั่ง Prisma จึงส่ง exception ไปจัดรูปแบบร่วมกัน [เปิด exception handler](<C:/Users/petom/Downloads/final-exam-for-6812346789/final-exam-for-6812346789/src/middlewares/error-handler.js>)

## Checks

เปิด [checks.http 32 กรณีในโปรเจกต์ Downloads](<C:/Users/petom/Downloads/final-exam-for-6812346789/final-exam-for-6812346789/checks.http>) ใน WebStorm ใช้ `http://127.0.0.1:3000` และฐานซ้อม `int161_mock` เมื่อรันเคสต่อเนื่องให้เริ่มจากฐานที่มีข้อมูล seed 10 รายการ

| เคส | สิ่งที่ยืนยัน |
| --- | --- |
| 01–16 | ค่า default, filter, relation, pagination, GET รายละเอียด และ `400` / `404` |
| 17–19 | POST ขาด field, media type ผิด และ brand ID ที่ไม่มีจริง |
| 20–22 | สร้างสินค้าชั่วคราว อ่านกลับ และทดสอบ ID ซ้ำ |
| 23–27 | PUT ที่ขาด field, มี ID ใน body, brand ID ผิด แล้วแก้จริงและ GET ตรวจผล |
| 28–32 | DELETE ตรวจ path, ลบจริงแบบ `204`, GET/PUT หลังลบ และ DELETE ซ้ำ |

เคส 20 สร้าง ID ชั่วคราวแล้วเก็บในตัวแปร `int161CrudId` ให้เคสต่อไปใช้ร่วมกัน เคส 29 ลบสินค้านั้นออก ถ้าหยุดรอบกลางทางหลังสร้างสินค้า ให้ใช้เคส 29 ลบสินค้าชั่วคราวของรอบนั้นก่อนเริ่มรอบใหม่

เวลาเปิดโค้ดหาคำตอบ ให้ตามสามจุดก่อน **schema เลือก input ที่ตำแหน่งไหน → handler อ่านค่าอะไรจาก `res.locals.input` → service เอาค่านั้นไปใส่ `where` หรือ `data` อย่างไร** แล้วค่อยดูว่า response ถูกส่งจาก route, validation middleware หรือ exception handler
