# Mock Test ภาคปฏิบัติ INT161 — Product CRUD

**โจทย์ซ้อมจากขอบเขตสอบและ starter ใน WebStorm · เวลาซ้อมแนะนำ 75 นาทีหลังตั้งค่าเสร็จ · 100 คะแนน · เปิดโน้ตได้**

ทำ API สินค้าให้ครบการเพิ่ม อ่าน แก้ และลบ โดยคงการกรอง แบ่งหน้า และแสดงแบรนด์ในผลลัพธ์ จับเวลาเมื่อเตรียมฐานข้อมูลและ Prisma Client เรียบร้อยแล้ว เมื่อทำเสร็จให้รัน [ชุดตรวจ HTTP](<C:/Users/petom/Downloads/final-exam-for-6812346789/final-exam-for-6812346789/checks.http>) หรือเปิด [คู่มือพาทำ](guide.md) เฉพาะขั้นที่ติด

| Endpoint | งาน | สถานะเมื่อสำเร็จ |
| --- | --- | --- |
| `GET /api/products` | อ่านรายการ กรอง และแบ่งหน้า | `200` |
| `GET /api/products/:id` | อ่านสินค้าหนึ่งรายการพร้อมแบรนด์ | `200` |
| `POST /api/products` | สร้างสินค้า | `201` |
| `PUT /api/products/:id` | แก้ข้อมูลสินค้าโดยส่ง field ที่แก้ได้ให้ครบ | `200` |
| `DELETE /api/products/:id` | ลบสินค้าหนึ่งรายการ | `204` |

## เตรียมก่อนจับเวลา

1. เปิดสำเนา starter `final-exam-for-6812346789` ใน WebStorm แล้วรัน `npm.cmd ci` ใน Terminal ที่โฟลเดอร์ `package.json`
2. รัน [seed.sql](seed.sql) บน MySQL สำหรับฝึก จะได้ฐาน `int161_mock` พร้อมสินค้า 10 รายการ คู่มือมีขั้น [เปิด MySQL ด้วย Docker](guide.md#docker-mysql) ถ้ายังไม่มีฐานที่ใช้ซ้อม
3. ตั้ง `.env` ให้ `DATABASE_URL` และ `DB_HOST`, `DB_PORT`, `DB_USER`, `DB_PASSWORD`, `DB_NAME` ชี้ไปที่ฐานฝึกเดียวกัน
4. ใน `prisma/schema.prisma` ให้เก็บ `generator` และ `datasource` เดิม แล้วเพิ่มโมเดลที่ให้ด้านล่างหากยังไม่มี หาก Client ที่สร้างใช้ import `.js` ภายในทั้งที่ไฟล์จริงเป็น `.ts` ให้เพิ่ม `importFileExtension = "ts"` ใน `generator client`
5. รัน `npx.cmd prisma generate --config .\prisma7.config.ts` จากโฟลเดอร์หลักของ starter

### Prisma models ที่โจทย์ให้

~~~prisma
model Brand {
  id       BigInt    @id
  code     String    @unique(map: "uq_brands_code") @db.Char(3)
  name     String    @db.VarChar(100)
  products Product[]

  @@map("brands")
}

model Product {
  id      BigInt @id
  name    String @db.VarChar(150)
  color   String @db.VarChar(30)
  brandId BigInt @map("brand_id")
  brand   Brand  @relation(fields: [brandId], references: [id], onDelete: Restrict, onUpdate: Cascade, map: "fk_products_brand")

  @@index([brandId], map: "idx_products_brand_id")
  @@map("products")
}
~~~

## ข้อ 1 — รายการสินค้า (30 คะแนน)

ทำ `GET /api/products` ให้กรองผล เรียง `id` จากน้อยไปมาก และแบ่งหน้า

| Query | กติกา |
| --- | --- |
| `page` | จำนวนเต็มบวก ค่าเริ่มต้น `1` สูงสุด `1000000` ตาม helper ใน starter |
| `limit` | จำนวนเต็มบวก ค่าเริ่มต้น `10` สูงสุด `50` |
| `name` | ไม่จำเป็นต้องส่ง ตัดช่องว่างหัวท้าย ยาว 1–50 ตัวอักษร แล้วค้นหาชื่อที่มีข้อความนี้อยู่ |
| `color` | ไม่จำเป็นต้องส่ง ตัดช่องว่างหัวท้าย ยาว 1–30 ตัวอักษร แล้วกรองตามสี |
| `brandCode` | ไม่จำเป็นต้องส่ง รับตัวอักษรอังกฤษพิมพ์ใหญ่ 3 ตัว แล้วกรองตาม `code` ของ `Brand` ที่สัมพันธ์กับสินค้า |

- เมื่อส่งหลาย filter ให้สินค้าผ่านทุกเงื่อนไข
- Query ที่ผิดกติกา ส่งซ้ำ หรือมี key นอกเหนือจากตาราง ให้ตอบ `400` ด้วย `code: "VALIDATION_FAILED"` และ `errors` ตามรูปแบบของ starter
- ข้อมูลสินค้าแต่ละชิ้นต้องมี `id` เป็น string, `name`, `color` และ `brand` ที่มีเฉพาะ `code` กับ `name`
- ใน `pagination` ส่ง `page`, `size`, `total`, `totalPages`, `hasNextPage` และ `hasPrevPage` ตามรูปแบบของ `apiResponse` ใน starter โดย `size` มาจาก `limit` และ `total` นับข้อมูลที่ผ่าน filter ทั้งหมดก่อนแบ่งหน้า
- `hasNextPage` เป็นจริงเมื่อ `page < totalPages` ส่วน `hasPrevPage` เป็นจริงเมื่อ `page > 1`
- ถ้าผลค้นหาเป็นศูนย์หรือขอหน้าที่เกิน ให้ตอบ `200` พร้อม `data: []` และตัวเลข pagination ตามจริง

ตัวอย่าง `GET /api/products?page=2&limit=2&name=Desk&color=black&brandCode=AUR` ต้องคืนสินค้า ID `"6"` และ `"10"` ตามลำดับ โดย `total = 4`, `totalPages = 2`, `hasNextPage = false` และ `hasPrevPage = true`

## ข้อ 2 — รายละเอียดสินค้า (15 คะแนน)

ทำ `GET /api/products/:id` โดยใช้รูปข้อมูลสินค้าแบบเดียวกับข้อ 1 และส่งผ่าน `apiResponse` แบบไม่มี `pagination`

| กรณี | ผลที่ต้องได้ |
| --- | --- |
| `/api/products/1` | `200` และสินค้าชื่อ `Desk Lamp` |
| `/api/products/abc` | `400` และ `code: "VALIDATION_FAILED"` เพราะ `id` ผิดรูปแบบ |
| `/api/products/999` | `404` และ `error.code: "NOT_FOUND"` เพราะ `id` ผ่าน validation แต่ไม่มีสินค้าในฐาน |

ใช้ schema สำหรับ `id` จาก starter ซึ่งรับจำนวนเต็มบวกในช่วง signed BigInt แล้วส่งกรณีไม่พบสินค้าเข้า exception handler ของ starter

## ข้อ 3 — สร้างสินค้า (20 คะแนน)

ทำ `POST /api/products` ให้รับ `Content-Type: application/json` และตรวจ body แบบ strict โดยทุก field ในตารางเป็นค่าบังคับ

| Field | กติกา |
| --- | --- |
| `id` | ID สินค้าใหม่ ใช้ `idSchema` จาก starter ส่งเป็น string ของจำนวนเต็มบวกในช่วง signed BigInt หรือ JSON number ที่เป็น safe integer บวก |
| `name` | string ตัดช่องว่างหัวท้ายแล้วต้องยาว 1–150 ตัวอักษร |
| `color` | string ตัดช่องว่างหัวท้ายแล้วต้องยาว 1–30 ตัวอักษร |
| `brandId` | ID ของแบรนด์ ใช้กฎเดียวกับ `id` และต้องอ้างถึงแบรนด์ที่มีจริง |

ตัวอย่าง body สำหรับซ้อม โดยเลือก `id` ที่ยังว่างในฐาน

~~~json
{ "id": "101", "name": "  Desk Study  ", "color": "black", "brandId": "1" }
~~~

เมื่อสร้างสำเร็จให้ตอบ `201` ผ่าน `apiResponse` แบบไม่มี `pagination` สินค้าใน `data` ใช้รูปเดียวกับ GET และ `name` ต้องเป็น `"Desk Study"` แบรนด์ ID `1` ให้ `brand: { "code": "AUR", "name": "Aurora" }` ในชุดข้อมูลซ้อม

- Body ขาด field, ผิดชนิด หรือมี key เกิน ให้ตอบ `400 VALIDATION_FAILED`
- Media type ที่ route ไม่รองรับ ให้ตอบ `415 UNSUPPORTED_MEDIA_TYPE` ตามรูปแบบของ starter
- `id` ซ้ำ ให้ตอบ `409` กับ `error.code: "UNIQUE_CONFLICT"` จาก Prisma `P2002`
- `brandId` มีรูปแบบถูกแต่ไม่มีแบรนด์ในฐาน ให้ตอบ `409` กับ `error.code: "RELATION_CONFLICT"` จาก Prisma `P2003`

## ข้อ 4 — แก้สินค้า (20 คะแนน)

ทำ `PUT /api/products/:id` ให้ใช้ `id` จาก path เลือกสินค้าที่จะแก้ Body ต้องเป็น JSON แบบ strict และส่ง `name`, `color` และ `brandId` ครบตามกฎข้อ 3 คำขอที่มี `id` ใน body ตอบ `400` เพราะโจทย์กำหนดตำแหน่ง ID ไว้ที่ path

~~~json
{ "name": "Desk Study Updated", "color": "white", "brandId": "2" }
~~~

เมื่อแก้สำเร็จให้ตอบ `200` พร้อมข้อมูลสินค้ารูปเดียวกับ GET โดย ID สินค้าเดิมยังใช้ได้ และ `brand` ต้องแสดง Nova เมื่อเปลี่ยน `brandId` เป็น `2`

- Path ผิดรูปแบบหรือ body ขาด field ให้ตอบ `400 VALIDATION_FAILED`
- Media type ที่ route ไม่รองรับ ให้ตอบ `415 UNSUPPORTED_MEDIA_TYPE`
- ID ผ่าน validation แต่ไม่มีสินค้า ให้ตอบ `404 NOT_FOUND`
- สินค้ามีอยู่แต่แบรนด์ใหม่ไม่มีในฐาน ให้ตอบ `409 RELATION_CONFLICT`

## ข้อ 5 — ลบสินค้า (10 คะแนน)

ทำ `DELETE /api/products/:id` ให้ตรวจ ID จาก path แล้วลบ record หนึ่งตัว เมื่อสำเร็จให้ตอบ `204` พร้อม response body ว่าง คำขอลบใช้ ID จาก URL และส่งได้โดยไม่มี JSON body

| กรณี | ผลที่ต้องได้ |
| --- | --- |
| ลบ ID ที่มีจริง | `204` และ GET ID เดิมหลังลบได้ `404` |
| ID ผิดรูปแบบ | `400 VALIDATION_FAILED` |
| ID ถูกแต่ไม่มี record หรือลบไปแล้ว | `404 NOT_FOUND` |

## การต่อ route และตรวจงาน (5 คะแนน)

ต่อ router ที่ `/api/products` ใน `src/app-for-6812346789.js` และวาง exception handler ไว้หลัง router เก็บ JSON replacer ที่แปลง `BigInt` เป็น string ไว้เพื่อให้ serialize ผลได้

รัน `node .\src\app-for-6812346789.js` แล้วเปิด [checks.http ฉบับ CRUD](<C:/Users/petom/Downloads/final-exam-for-6812346789/final-exam-for-6812346789/checks.http>) ใน WebStorm ชุดตรวจมี **32 กรณี** เคส 01–16 เป็น GET ส่วนเคส 17–32 ตรวจการเขียนข้อมูลและใช้สินค้าชั่วคราวที่สร้างแล้วลบในรอบเดียว ให้รันส่วนที่เขียนข้อมูลกับฐานซ้อม `int161_mock`

| ส่วนที่ตรวจ | คะแนน |
| --- | ---: |
| GET รายการ · Query validation, filtering, relation, sorting และ pagination | 30 |
| GET รายละเอียด · ID validation, DTO และ `404` | 15 |
| POST · Schema, `201`, duplicate และ foreign key | 20 |
| PUT · ตรวจ params กับ body, แก้ข้อมูลจริง, `404` และ `409` | 20 |
| DELETE · ลบจริง, `204`, ID validation และ `404` | 10 |
| ต่อ router และ exception handler ใน app | 5 |
| **รวม** | **100** |

แบ่งเวลาซ้อม 10 นาทีอ่านโจทย์และวาง schema, 20 นาทีทำ GET, 20 นาทีทำ POST กับ PUT, 10 นาทีทำ DELETE และต่อ exception handler แล้วเหลือ 15 นาทีรันชุดตรวจ
