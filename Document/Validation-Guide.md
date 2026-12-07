# คู่มือ Input Validation ด้วย Zod 4 สำหรับ Backend INT161

ใช้ค้นวิธีทำโจทย์ใน WebStorm โดยอิง **Express 5, Zod 4.6.7 และ Prisma 7** ในโปรเจกต์ `final-exam-for-6812346789` ที่อยู่ใน `Downloads` ตัวอย่างเริ่มจาก API สินค้าที่คุณมีอยู่ แล้วต่อยอดไปถึงการตรวจ JSON body, PATCH, กฎหลาย field และการจัดการ exception

| ถ้าโจทย์บอกว่า | ส่วนที่เปิดดู |
| --- | --- |
| ให้ตรวจข้อมูลที่มากับ URL หรือ JSON | [เลือกตำแหน่งและเขียนสัญญาของ input](#read-the-task) |
| ให้รู้ว่า middleware ส่งข้อมูลต่อยังไง | [ลำดับการทำงานใน starter](#request-flow) |
| ให้เลือก `optional`, `nullable`, `default` หรือ `strictObject` | [กฎพื้นฐานของ Zod](#zod-recipes) |
| ให้ตรวจ `page`, `limit`, `id` หรือ filter | [Query และ path params](#query-and-params) |
| ให้ทำ `POST`, `PUT` หรือ `PATCH` พร้อม validate | [ตรวจ JSON body](#json-body) |
| ให้ราคาต่ำสุดไม่เกินราคาสูงสุด หรือ end หลัง start | [กฎที่ใช้หลาย field](#cross-field-rules) |
| ให้แยก `400`, `415`, `422`, `404` และ `409` | [HTTP error contract](#http-contract) |
| อยากลอง schema เร็ว ๆ หรือเทสผ่าน WebStorm | [ทดสอบ](#test-in-webstorm) |
| ได้ error แล้วไม่รู้ว่าต้องแก้ตรงไหน | [แก้ปัญหาตามอาการ](#troubleshooting) |

## Read the task

ก่อนเขียนโค้ด ให้จดสี่อย่างสำหรับแต่ละ endpoint ได้แก่ **ข้อมูลมาจากไหน**, **input ที่ยอมรับ**, **ค่าที่ service ควรได้รับ**, และ **status เมื่อไม่ผ่าน** สมมติโจทย์ให้ `PATCH /api/products/10?preview=false` พร้อม body `{ "name": "  Desk Lamp  " }`

| ข้อมูล | อ่านจาก | ก่อน validate | หลัง validate ถ้าใช้กฎในคู่มือ |
| --- | --- | --- | --- |
| `id` ใน `/products/:id` | `req.params.id` | `"10"` | `10n` เมื่อ Prisma model ใช้ `BigInt` |
| `preview` หลัง `?` | `req.query.preview` | `"false"` | `false` ชนิด boolean |
| `name` ใน JSON | `req.body.name` | `"  Desk Lamp  "` | `"Desk Lamp"` หลัง trim |

คำว่า *optional* แปลว่าละ field ได้ คำว่า *nullable* แปลว่าส่ง `null` ได้ ส่วน *default* คือค่าที่ระบบเติมเมื่อไม่มี input ให้จดทั้งสามอย่างแยกกันก่อนเลือกเมธอด Zod

แบ่งหน้าที่ของกฎตามสิ่งที่ต้องใช้เพื่อตัดสิน กฎรูปแบบและชนิดข้อมูลอยู่ใน **Zod** เช่น `limit` ต้องเป็นจำนวนเต็มบวก การเช็กว่ามีสินค้าจริงอยู่ใน **service และ Prisma** โครงสร้างฐานใช้ **unique constraint และ foreign key** บังคับความถูกต้องแม้หลาย request ทำงานพร้อมกัน [สไลด์ Input Validation INT161](<C:/Users/petom/Documents/Focus/Module 3/Backend/Materials/11-INT161-Validation.pdf>)

## Request flow

~~~mermaid
flowchart LR
  A["HTTP request"] --> B["Express อ่าน path, query และ JSON body"]
  B --> C{"validate(locations) เรียก safeParseAsync"}
  C -->|"ไม่ผ่าน"| D["ตอบ VALIDATION_FAILED"]
  C -->|"ผ่าน"| E["เก็บผลใน res.locals.input"]
  E --> F["Route ส่งค่าที่ parse แล้วให้ service / Prisma"]
~~~

เปิด [validate.js](<C:/Users/petom/Downloads/final-exam-for-6812346789/final-exam-for-6812346789/src/middlewares/validate.js>) แล้วดูว่า `validate({ query: schema })` เอา schema ไปผูกกับตำแหน่ง `query` จากนั้น middleware รวม `body`, `params` และ `query` เพื่อ parse ตามกฎที่ route ระบุ ตัวอย่าง route รายการจริงอ่านผลจาก `res.locals.input.query` [product-route.js](<C:/Users/petom/Downloads/final-exam-for-6812346789/final-exam-for-6812346789/src/routes/product-route.js>)

~~~js
router.get('/', validate({ query: mockProductQuerySchema }), async (_req, res) => {
  const { data, pagination } = await listProducts(res.locals.input.query)
  return apiResponse(res, data, pagination)
})
~~~

- ตอนสำเร็จ `result.data` คือ output ที่ถูก trim, coerce, transform หรือเติม default ตามกฎแล้ว ใน Express 5 ให้ใช้ `res.locals.input` ส่งผล parse ไปยัง handler เพราะ `req.query` เป็น getter
- ตอนผิด `result.error.issues` มีรายการปัญหา เช่น path `['query', 'limit']` ซึ่ง starter จัดเป็น `"query.limit"` เมื่อพบ nested array อาจเห็น field แบบ `"body.items.0.quantity"`
- `validate.js` เรียก `next()` เฉพาะเมื่อผ่าน ชั้น service จึงเริ่มทำงานหลัง input ผ่านกฎแล้ว
- สำหรับ endpoint ที่รับ password หรือข้อมูลส่วนตัว ให้เอา log ที่พิมพ์ `res.locals.input` ออกและเก็บเฉพาะข้อมูลที่จำเป็น เช่นชื่อ field และรหัส error

[Zod basic usage](https://zod.dev/basics) · [Express 5 และ req.query](https://expressjs.com/en/guide/migrating-5/#req.query)

| วิธี parse | ใช้ตอนไหน | เมื่อ input ผิด schema |
| --- | --- | --- |
| `schema.parse(input)` | อยากรับผลโดยตรงและจัดการ error ด้านนอก | throw `ZodError` |
| `schema.safeParse(input)` | อยากแตกเงื่อนไขในโค้ดโดยดู `success` | คืน `{ success: false, error }` |
| `await schema.parseAsync(input)` | schema มี async refinement หรือ transform | Promise reject ด้วย `ZodError` |
| `await schema.safeParseAsync(input)` | middleware ต้องรองรับ schema ที่มี async ด้วย | คืนผล validation แบบ `success` |

ใน callback ของ `refine` ให้คืน `false` เมื่อกฎไม่ผ่าน ถ้า callback โยน exception จากระบบ เช่นการเชื่อมต่อฐานล้มเหลว ให้จัดการผ่าน exception handler ตามสาเหตุ

## Zod recipes

ตัวอย่างในส่วนนี้ใช้ `import { z } from 'zod'` ถ้าเขียน schema ใน `src/schemas/` แล้วมี helper ใน `common-schema.js` อยู่แล้ว ให้นำมาใช้ตามเงื่อนไขที่ตรงโจทย์

| โจทย์ต้องการ | กฎตัวอย่าง | สิ่งที่ได้ |
| --- | --- | --- |
| ข้อความหลัง trim ยาว 1–150 | `z.string().trim().min(1).max(150)` | ค่าที่คืนถูกตัดช่องว่างแล้ว ข้อความล้วนช่องว่างจะตกกฎ |
| JSON number เป็นจำนวนเต็มบวก | `z.number().int().positive()` | `3` ผ่าน ส่วน `"3"` เป็น string |
| ยอมให้จำนวนเป็น 0 และจำกัดสูงสุด | `z.number().int().min(0).max(100)` | เช่น จำนวนคงเหลือหรือคะแนน |
| ค่าใดค่าหนึ่งเท่านั้น | `z.enum(['black', 'white'])` | ยอมรับ string ตามรายการ |
| รูปแบบรหัสที่กำหนด | `z.string().regex(/^[A-Z]{3}$/)` | เช่น `AUR` จำนวนสามตัวพอดี |
| รูปแบบ email, UUID หรือวันที่ | `z.email()`, `z.uuid()`, `z.iso.date()` | ตรวจรูปแบบแต่ละประเภท |
| อย่างน้อยหนึ่งรายการใน array | `z.array(z.string()).min(1).max(20)` | จำกัดทั้งชนิดของสมาชิกและจำนวนสมาชิก |
| ละ field ได้ | `z.string().optional()` | รับ string หรือ `undefined` |
| ส่ง `null` ได้ | `z.string().nullable()` | รับ string หรือ `null` |
| ละได้หรือส่ง `null` ได้ | `z.string().nullish()` | รับทั้ง string, `undefined` และ `null` |
| เติมค่า `10` เมื่อไม่ได้ส่ง | `z.number().default(10)` | ค่า default ใช้เมื่อ input เป็น `undefined` |

### Unknown keys และค่าที่ไม่ได้ส่ง

- `z.object({...})` ตัด key ที่ไม่ได้ประกาศจากผล parse เช่น `{ name, role }` อาจเหลือ `{ name }`
- `z.strictObject({...})` ทำให้ผิด validation เมื่อมี key เกิน เหมาะกับโจทย์ที่กำหนดชื่อ field ชัดเจน โดยเฉพาะ body ที่ใช้เขียนฐาน
- ใน Zod 4 `.default()` ต้องใส่ค่าชนิด **output** และคืนค่านั้นทันทีเมื่อ input เป็น `undefined` เช่น schema ที่แปลง string เป็น number ใช้ `.default(10)` ถ้าต้องการให้ string ค่าเริ่มต้นผ่านกฎแปลงด้วยให้ใช้ `.prefault('10')`
- ใน Zod 4 ถ้า field เดิมมี default แล้วนำไปทำ `.partial()` output ยังอาจมีค่าที่เติมมา จึงควรสร้าง schema กลางที่ไม่มี default สำหรับ PATCH แล้วเติม default เฉพาะ schema ตอน Create เมื่อโจทย์ต้องการ

[Zod schema API](https://zod.dev/api)

### Boolean จาก URL กับ boolean ใน JSON

~~~js
const previewQuery = z.enum(['true', 'false'])
  .transform(value => value === 'true')
  .default(false)

const preferencesBody = z.strictObject({
  subscribed: z.boolean(),
})
~~~

สำหรับ `?preview=false` ค่าที่ส่งคือข้อความ `"false"` ถ้าใช้ `z.coerce.boolean()` จะผ่านกฎ `Boolean(input)` ของ JavaScript และได้ `true` เพราะเป็นข้อความที่มีตัวอักษร ใช้ enum แล้ว map ค่าเองเมื่อต้องการรับเฉพาะ `true` และ `false` ส่วน JSON `{ "subscribed": false }` เป็น boolean อยู่แล้ว

## Query and params

### Query ที่ใช้ใน Mock Test

ใน `mock-product-query.js` ตัวที่ route `GET /api/products` import คือ `mockProductQuerySchema` ซึ่งใช้ `paginationFields`, `text` และ `capitalText` จาก starter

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

`paginationFields` ใช้ `page` เริ่มที่ `1`, `limit` เริ่มที่ `10` และจำกัด `limit` สูงสุด `50` ตามกติกาใน starter หลักของการแปลงเลขจาก URL คือ **เช็กรูปแบบ → แปลง → เช็กช่วง** หากโจทย์ให้เขียนเอง ตัวอย่างด้านล่างทำกฎ `limit` ให้ครบ

~~~js
const limitFromQuery = z.string()
  .max(10)
  .regex(/^[1-9]\d*$/, 'limit must be a positive integer')
  .transform(Number)
  .pipe(z.number().int().min(1).max(50))
  .default(10)
~~~

| Input | ผลด้วยกฎนี้ |
| --- | --- |
| ไม่มี `limit` | ได้เลข `10` |
| `?limit=5` | ได้เลข `5` |
| `?limit=` หรือ `?limit=0` | ผิดกฎจำนวนเต็มบวก |
| `?limit=51` | ผ่านรูปแบบ แต่ผิดช่วง |
| `?limit=1e1`, `?limit=5.0` หรือ `?limit=05` | ผิดรูปแบบตาม regex ที่เลือกใน starter |
| `?limit=2&limit=3` | parser ของ Express ใน starter ให้ array จึงตก schema ที่กำหนดเป็น string |

`z.coerce.number()` ใช้ `Number(input)` เหมาะเมื่อ contract ยอมรับรูปแบบที่ JavaScript แปลงได้ แบบ regex เหมาะเมื่อโจทย์ระบุว่ารับเฉพาะตัวเลขฐานสิบใน URL ตัวอย่างสำคัญคือ `Number('')` ได้ `0` ถ้ากฎยอมให้ 0 ให้พิจารณาแยกกรณีข้อความว่างก่อนแปลง [Zod Coercion](https://zod.dev/api#coercion)

### `:id` ที่จะส่งให้ Prisma

ใน starter `idParamsSchema` ใช้ `idSchema` ตรวจเลขจำนวนเต็มบวกตามช่วง signed `BIGINT` แล้ว transform เป็น JavaScript `BigInt` สำหรับ JSON body schema เดียวกันรับ number ที่เป็น safe integer ด้วย เมื่อ ID เกิน `Number.MAX_SAFE_INTEGER` ให้ส่งเป็น string เพื่อรักษาเลขทุกหลัก

~~~js
router.get('/:id', validate({ params: idParamsSchema }), async (_req, res) => {
  const { id } = res.locals.input.params
  const product = await findProduct(id)
  return apiResponse(res, product)
})
~~~

`/api/products/1` ส่ง `1n` ให้ service ส่วน `/api/products/abc` หยุดที่ validator และ `/api/products/9223372036854775808` เกินช่วง signed `BIGINT` ไฟล์ app มี JSON replacer ส่งค่า `BigInt` กลับเป็น string จึงเห็น ID เป็น `"1"` ใน response [common-schema.js](<C:/Users/petom/Downloads/final-exam-for-6812346789/final-exam-for-6812346789/src/schemas/common-schema.js>) · [Prisma BigInt](https://www.prisma.io/docs/orm/v7/prisma-client/special-fields-and-types#working-with-bigint)

## JSON body

ส่วนนี้ใช้เมื่อโจทย์ให้เพิ่ม **สร้างหรือแก้สินค้า** โดยใช้ model `Product` ในสำเนา Downloads ซึ่งมี `id`, `name`, `color` และ `brandId` ให้ดู field จาก model ของโจทย์ก่อนเลือก schema ตัวอย่าง `productCreateSchema` ใน starter ที่มี `sku`, `price` และ `storageGb` ใช้ศึกษารูปแบบการเขียนกฎของ field เหล่านั้นได้

### กำหนด Create และ PATCH จากกฎกลาง

สร้าง `src/schemas/product-write-schema.js` เพื่อให้ Create ต้องส่งทุก field ที่จำเป็น ส่วน PATCH แก้เฉพาะ field ที่อนุญาตให้แก้ได้และต้องส่งมาอย่างน้อยหนึ่งตัว

~~~js
import { z } from 'zod'
import { idSchema, nonEmptyPatch, text } from './common-schema.js'

const productFields = z.strictObject({
  name: text(150),
  color: text(30),
  brandId: idSchema,
})

export const createProductBody = productFields.extend({ id: idSchema })
export const patchProductBody = nonEmptyPatch(productFields)
~~~

`Product.id` ในฐานซ้อมต้องส่งเองตอน Create เพราะ schema นี้กำหนด `@id` โดยไม่มี `autoincrement()` เมื่อแก้สินค้าให้เลือก ID จาก path `/:id` ส่วน body อนุญาตเฉพาะ `name`, `color` และ `brandId`

| แบบแก้ข้อมูล | Schema ที่ใช้ | ตัวอย่าง |
| --- | --- | --- |
| `POST` สร้างใหม่ | `createProductBody` | ต้องมีทุก field สำหรับสร้าง รวม ID ตาม model นี้ |
| `PUT` แทนค่าทั้งชุด | `productFields` ตาม contract แบบเต็ม | ส่งครบทุก field ที่เปลี่ยนได้ |
| `PATCH` แก้บาง field | `nonEmptyPatch(productFields)` | `{ "color": "white" }` ผ่าน ส่วน `{}` และ `{ "id": "9" }` ผิดกฎ |

`nonEmptyPatch` ใน starter ทำ `.partial()` ก่อนเช็กว่ามีอย่างน้อยหนึ่งค่าที่เป็นข้อมูลจริง ทำให้ field ที่ละไว้ไม่ถูกส่งไปเปลี่ยนใน Prisma สำหรับ `null` ให้ยอมรับเฉพาะ field ที่ schema และฐานรองรับการล้างค่า

### ต่อกับ Express และใช้ค่าที่ผ่าน validation

ใน `src/routes/product-route.js` เพิ่ม import ของ schema, `requireJson` และ `prisma` ลำดับคือ **ตรวจ media type → validate → ใช้ผล parse** ถ้าจะลองในสำเนาฝึก ให้แทนที่ route `POST /` ตัวอย่างเดิมด้วยโค้ดด้านล่าง แล้วเพิ่ม route `PATCH` ก่อน `export default router`

~~~js
import { requireJson } from '../middlewares/validate.js'
import { createProductBody, patchProductBody } from '../schemas/product-write-schema.js'
import { prisma } from '../configs/prisma-client.js'
~~~

~~~js
router.post('/', requireJson, validate({ body: createProductBody }), async (_req, res) => {
  const product = await prisma.product.create({ data: res.locals.input.body })
  return apiResponse(res, product, null, 201)
})

router.patch('/:id', requireJson, validate({
  params: idParamsSchema,
  body: patchProductBody,
}), async (_req, res) => {
  const { params, body } = res.locals.input
  const product = await prisma.product.update({ where: { id: params.id }, data: body })
  return apiResponse(res, product)
})
~~~

- `app.use(express.json())` อ่าน JSON ที่ client ส่งมาก่อน route `requireJson` ของ starter ตรวจว่า request ใช้ media type `application/json` ส่วน `validate` เช็กโครงสร้างของ body ที่อ่านแล้ว
- ใน `PATCH /api/products/101` ให้ตาม `params.id` ไปที่ `where.id` และตาม `body` ไปที่ `data` จะเห็นจุดที่แยกข้อมูลระบุแถวออกจากข้อมูลที่ต้องแก้
- ถ้า `brandId` แปลงเป็น `1n` ได้ การตรวจรูปแบบผ่านแล้ว ต่อจากนั้น MySQL ใช้ foreign key เช็กว่าแบรนด์ ID 1 มีจริงอยู่หรือไม่

### เมื่อโจทย์มี array ซ้อนอยู่ใน body

~~~js
const orderBody = z.strictObject({
  items: z.array(z.strictObject({
    productId: idSchema,
    quantity: z.number().int().min(1).max(100),
  })).min(1).max(20),
})
~~~

ตัวอย่าง `{ "items": [{ "productId": "1", "quantity": 0 }] }` จะเกิด issue ที่ `body.items.0.quantity` เมื่อส่งผ่าน middleware โครงแบบนี้ตรวจทั้งจำนวนรายการและรายละเอียดของสมาชิกแต่ละรายการได้ใน schema เดียว

## Cross-field rules

### เปรียบเทียบวันที่เริ่มกับวันสิ้นสุด

ใช้ `.refine()` ระดับ object เมื่อกฎต้องรู้ค่ามากกว่าหนึ่ง field ตัวอย่างนี้ใช้วันที่แบบ `YYYY-MM-DD` ทั้งสองค่า จึงเปรียบเทียบตามลำดับวันได้โดยตรง และกำหนด `path: ['end']` ให้ client รู้ว่าควรแก้ field ใด

~~~js
const promotionBody = z.strictObject({
  start: z.iso.date(),
  end: z.iso.date(),
}).refine(({ start, end }) => end > start, {
  path: ['end'],
  message: 'วันสิ้นสุดต้องมาหลังวันเริ่มต้น',
})
~~~

ถ้าโจทย์ให้วันเวลาแบบมี timezone offset ให้ตรวจรูปแบบที่โจทย์รับแล้วเปรียบเทียบ timestamp เช่น `Date.parse(end) > Date.parse(start)`

### ช่วงราคาจาก query ต้องส่งมาคู่กัน

ตัวอย่างนี้รับราคา `Decimal(10,2)` แปลงเป็นจำนวนสตางค์ด้วย `BigInt` เฉพาะหลังรูปแบบราคาผ่านกฎ แล้วใช้ค่านั้นเทียบช่วงโดยรักษา output เป็น string ถ้าจะส่งให้ field `Decimal` ใน Prisma สามารถสร้าง `new Prisma.Decimal(value)` จาก string ที่ตรวจแล้วได้

~~~js
const priceText = z.string()
  .max(11)
  .regex(/^(0|[1-9]\d{0,7})(\.\d{1,2})?$/, 'รูปแบบราคาไม่ถูกต้อง')
  .transform(text => {
    const [whole, fraction = ''] = text.split('.')
    const cents = BigInt(whole) * 100n + BigInt(fraction.padEnd(2, '0'))
    return { text, cents }
  })

const priceQuery = z.strictObject({
  minPrice: priceText.optional(),
  maxPrice: priceText.optional(),
}).refine(
  ({ minPrice, maxPrice }) => (minPrice === undefined) === (maxPrice === undefined),
  { path: ['maxPrice'], message: 'ต้องส่งราคาต่ำสุดและสูงสุดมาคู่กัน' },
).refine(
  ({ minPrice, maxPrice }) => !minPrice || !maxPrice || minPrice.cents <= maxPrice.cents,
  { path: ['maxPrice'], message: 'ราคาสูงสุดต้องไม่น้อยกว่าราคาต่ำสุด' },
).transform(
  ({ minPrice, maxPrice }) => ({ minPrice: minPrice?.text, maxPrice: maxPrice?.text }),
)
~~~

ใน starter มีตัวอย่าง `productQuerySchema` ที่ใช้วิธีสลับค่าราคาถ้าส่งช่วงกลับด้าน คู่มือนี้เลือกตอบ validation error สำหรับโจทย์ที่กำหนดว่า `minPrice ≤ maxPrice` ถ้าโจทย์กำหนดให้ปรับค่าอัตโนมัติ ใช้ `.transform()` ตามกติกาที่ระบุ ส่วน route รายการใน Mock Test ปัจจุบันใช้ `mockProductQuerySchema` ซึ่งรับ `name`, `color` และ `brandCode` เป็นตัวกรอง [ดู schema ในโปรเจกต์](<C:/Users/petom/Downloads/final-exam-for-6812346789/final-exam-for-6812346789/src/schemas/mock-product-query.js>) · [Prisma Decimal](https://www.prisma.io/docs/orm/v7/prisma-client/special-fields-and-types#working-with-decimal)

### กฎ async และกฎที่ต้องให้ฐานช่วยบังคับ

ถ้าโจทย์ต้องการเช็กข้อมูลกับแหล่งอื่น `.refine(async value => ...)` รองรับการรอผล ให้ใช้ `safeParseAsync` ตาม middleware ของ starter กฎที่ต้องกันข้อมูลซ้ำยังต้องมี unique constraint ใน MySQL เพราะสอง request อาจตรวจพร้อมกันและเห็นว่ายังไม่มีค่าเดียวกัน ผลจาก constraint เช่น `P2002` จึงควรถูกแปลงเป็น response ตามสัญญา API แม้จะมีการเช็กเบื้องต้นแล้ว

## HTTP contract

| สถานการณ์ | ควรตามดูที่ไหน | สถานะตามตัวอย่าง |
| --- | --- | --- |
| JSON ผิดไวยากรณ์ เช่น ขาดวงเล็บปิด | `express.json()` และ exception handler | `400` |
| Body ใหญ่เกิน limit ที่ตั้งไว้ | Body parser | `413` |
| Endpoint รับ JSON แต่ส่ง media type อื่น | `requireJson` | `415` |
| `limit=0` หรือ JSON ถูกไวยากรณ์แต่ field ผิดกฎ | `validate` และ Zod | Starter และ Mock Test ใช้ `400 VALIDATION_FAILED` ส่วนสไลด์ใช้ `422` ในตัวอย่าง JSON ที่อ่านได้แต่ผิด input contract |
| ค่า ID ใช้ค้นได้ แต่ไม่พบ record | Service ใช้ `findUniqueOrThrow` หรือโยน AppError | `404` เช่น `P2025` |
| ID หรือค่า unique ซ้ำ ฐานปฏิเสธ | Prisma error handler | `409` เช่น `P2002` |
| ส่ง foreign key ที่ไม่ตรงหรือขัดความสัมพันธ์ในฐาน | Prisma error handler | `409` ตาม starter เมื่อเจอ `P2003` |

ให้ยึด status และโครง JSON ที่โจทย์หรือชุดตรวจระบุ เช่น validation middleware ในไฟล์จริงส่ง `code` ที่ระดับบน ส่วน exception handler ส่ง `error.code` ใต้ `error` [สไลด์ INT161 หน้า 16–18](<C:/Users/petom/Documents/Focus/Module 3/Backend/Materials/11-INT161-Validation.pdf>) · [HTTP Semantics](https://www.rfc-editor.org/rfc/rfc9110.html#section-15.5) · [Prisma Error Reference](https://www.prisma.io/docs/orm/v7/reference/error-reference)

ตัวอย่างโครง response สำหรับ `?limit=51` ข้อความ `message` ขึ้นกับกฎที่ผิด

~~~json
{
  "success": false,
  "code": "VALIDATION_FAILED",
  "errors": [
    { "field": "query.limit", "message": "Too big: expected number to be <=50" }
  ]
}
~~~

ถ้าโจทย์ต้องแยก JSON ผิดรูปกับ field ผิดกฎ ให้เพิ่ม branch เหล่านี้ใน error middleware ก่อนส่วนจัด Prisma error ส่งข้อความคงที่และใช้ `err.type` ตัดสินชนิดปัญหา

~~~js
if (err.type === 'entity.parse.failed') {
  return res.status(400).json({
    success: false,
    error: { code: 'INVALID_JSON', message: 'JSON ที่ส่งมามีรูปแบบไม่ถูกต้อง' },
  })
}

if (err.type === 'entity.too.large') {
  return res.status(413).json({
    success: false,
    error: { code: 'BODY_TOO_LARGE', message: 'ข้อมูลมีขนาดเกินกำหนด' },
  })
}
~~~

วาง error middleware หลัง mount routes ใน `app` เพื่อจัด error จาก parser และ async handlers ได้ ตัวอย่าง `app.use(express.json({ limit: '32kb' }))` ตั้ง limit ของ parser ได้เมื่อตัวโจทย์ระบุขนาด [Express body-parser errors](https://expressjs.com/en/resources/middleware/body-parser/#errors)

## Test in WebStorm

### ลอง schema โดยยังไม่ต้องเปิด MySQL หรือ Express

เปิด Terminal ในโฟลเดอร์ของ starter แล้ววาง PowerShell ทั้งบล็อก

~~~powershell
@'
import { mockProductQuerySchema } from './src/schemas/mock-product-query.js'

for (const input of [{}, { page: '2', limit: '5' }, { limit: '0' }, { limit: ['2', '3'] }]) {
  const result = mockProductQuerySchema.safeParse(input)
  console.dir(result.success ? result.data : result.error.issues, { depth: null })
}
'@ | node --input-type=module -
~~~

สองรายการแรกควรได้ค่า `{ page: 1, limit: 10 }` และ `{ page: 2, limit: 5 }` ส่วนอีกสองรายการควรได้ issues ที่ `limit` วิธีนี้ช่วยดูได้ทันทีว่า schema แปลง input ไปเป็นชนิดอะไร

### ทดสอบผ่าน HTTP Client

รัน `node .\src\app-for-6812346789.js` แล้วเปิด [checks.http ของ Mock Test](<C:/Users/petom/Downloads/final-exam-for-6812346789/final-exam-for-6812346789/checks.http>) เคส 08–12 และ 14–15 ตรวจว่า query หรือ ID ที่ผิดถูกปฏิเสธก่อน query ฐาน ลองคำขอหนึ่งรายการด้านล่างในไฟล์ `validation-checks.http` ได้ [คู่มือ WebStorm HTTP Client](https://www.jetbrains.com/help/webstorm/http-client-in-product-code-editor.html)

~~~http
@baseUrl = http://localhost:3000

### Reject a limit outside the supported range
GET {{baseUrl}}/api/products?limit=51

> {%
  client.test("Validation rejects limit 51", function () {
    client.assert(response.status === 400, "Expected status 400");
    client.assert(response.body.code === "VALIDATION_FAILED", "Expected validation code");
    client.assert(response.body.errors.some(issue => issue.field === "query.limit"), "Expected query.limit issue");
  });
%}
~~~

ถ้าต่อ route เขียนข้อมูลตามส่วน [JSON body](#json-body) แล้ว ให้ลองเพิ่มเคสเหล่านี้ในฐานซ้อม

| Request | ผลที่คาด |
| --- | --- |
| `POST /api/products` กับ JSON `{ "id": "101", "name": "  Practice Desk  ", "color": "black", "brandId": "1" }` | `201` เมื่อ ID 101 ยังว่างและมี Brand 1 ชื่อใน response ถูก trim |
| `PATCH /api/products/101` กับ `{ "color": "white" }` | `200` เมื่อมี Product 101 |
| `PATCH /api/products/101` กับ `{}` หรือ `{ "id": "2" }` | `400` จาก non-empty patch หรือ unknown key |
| `POST` ส่ง `Content-Type: text/plain` | `415` จาก `requireJson` |
| `POST` ส่ง `Content-Type: application/json` แต่ body ขาด `}` | `400` จาก JSON parser |
| `POST` ซ้ำด้วย product ID เดิมที่มีอยู่แล้ว | `409` จาก unique constraint |

## Troubleshooting

| อาการ | ตรวจอะไร |
| --- | --- |
| `req.body` ว่างแม้ส่งข้อมูล | เช็ก `Content-Type` ว่าเป็น `application/json` และ `app.use(express.json())` อยู่ก่อน route |
| Prisma บอก `skip` หรือ `take` ได้ string | อ่านจาก `res.locals.input.query` และตรวจว่า schema ใช้ transform หรือ coercion แล้ว |
| ส่ง `?preview=false` แต่ได้ `true` | เช็กว่าใช้ `z.coerce.boolean()` อยู่หรือเปล่า แบบรับข้อความ `true/false` ใช้ enum แล้ว map ตามตัวอย่าง |
| ส่ง query ซ้ำแล้ว parse ไม่ได้ | เช็กว่า contract ต้องรับค่าเดียวหรือหลายค่า ถ้ารับหลายค่าให้ประกาศและตรวจ array |
| `.optional()` ยังปฏิเสธ `null` | กฎที่อนุญาต `null` ใช้ `.nullable()` หรือ `.nullish()` ตามที่โจทย์บอก |
| PATCH `{}` ผ่านหรือมี field default โผล่มา | เช็ก `nonEmptyPatch` และตรวจว่า schema ต้นทางของ PATCH มี default ของ Create อยู่หรือไม่ |
| Regex ผ่าน แต่ Prisma แจ้ง ID เกินช่วง | เช็กช่วง `BIGINT` และแปลงจาก string โดยตรง ID ที่ใหญ่มากให้ client ส่งเป็น string |
| เห็น `query` หรือ `body` เป็นชื่อ field โดยไม่มีชื่อ key ย่อย | เปิด `issue.code` ดูกรณี `unrecognized_keys` ข้อมูล key เกินอยู่ใน `issue.keys` ของ Zod |
| Async refine แจ้ง error ตอนเรียก `safeParse` | เปลี่ยนเป็น `await safeParseAsync(...)` และเช็กว่า caller รอ Promise แล้ว |
| Zod ผ่าน แต่ได้ `404` หรือ `409` | ไปดูเงื่อนไขใน query และข้อบังคับของฐาน เช่น FK, unique หรือ target record |

ก่อนส่งงาน ให้ลอง **เคสปกติหนึ่งเคส เคสขอบเขตหนึ่งเคส และเคสผิดรูปหนึ่งเคส** เช่น `limit=5`, `limit=50` และ `limit=51` จากนั้นตามให้ได้ว่าคำขอผ่านถึง service หรือหยุดที่ validator และ response ตรงกับสัญญาของโจทย์หรือไม่
