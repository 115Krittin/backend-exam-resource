# คู่มือ Prisma ORM 7 สำหรับ Backend INT161

ใช้กับ starter ของคุณบน WebStorm ที่รัน **Node.js 24, JavaScript แบบ ES Modules, Express, Zod และ MySQL ผ่าน Prisma ORM 7.10.1** ตัวอย่างอิงโมเดล `Brand` กับ `Product` ในฐานซ้อม `int161_mock`

| ถ้ากำลังทำเรื่องนี้ | อ่านส่วนนี้ |
| --- | --- |
| ตั้งค่าโปรเจกต์ สร้าง Client หรือเลือกคำสั่ง CLI | [Setup](#setup) |
| อ่าน model และไล่ foreign key | [Schema](#schema) |
| เลือกคำสั่งหา เพิ่ม แก้ไข หรือลบข้อมูล | [CRUD](#crud) |
| ค้นหา กรอง และเรียง | [Filtering](#filtering) |
| ดึงข้อมูลที่สัมพันธ์กันและกรองผ่าน relation | [Relations](#relations) |
| ทำหน้ารายการและคำนวณจำนวนหน้า | [Pagination](#pagination) |
| ต่อกับ Express, Zod และ exception handler | [Express integration](#express-integration) |
| ไล่สาเหตุเมื่อเจอ error | [Troubleshooting](#troubleshooting) |

## Setup

Prisma Client คือส่วนที่โค้ดของคุณเรียกเพื่อสั่งงานฐาน เช่น `prisma.product.findMany(...)` ส่วน Prisma CLI ใช้จัดการ schema และสร้าง Client เช่น `prisma generate` ทั้งสองส่วนเริ่มจาก model เดียวกัน

~~~mermaid
flowchart LR
    A["schema.prisma"] -->|"prisma generate"| B["generated/prisma/client.ts"]
    B --> C["prisma-client.js"]
    C -->|"export prisma"| D["product-service.js"]
    D -->|"query ผ่าน adapter"| E["MySQL"]
~~~

### ตั้งค่าใน WebStorm

เปิด Terminal ที่โฟลเดอร์ซึ่งมี `package.json` ถ้ายังไม่ได้ติดตั้ง dependencies ให้รัน `npm.cmd ci` สำหรับ starter นี้มี Prisma และ adapter อยู่ในรายการแพ็กเกจแล้ว

ตั้ง `.env` ให้ **Prisma CLI** และ **แอป Express** ใช้ host, port และชื่อฐานเดียวกัน ตัวอย่างนี้ใช้ค่าจำลองและพอร์ต `3306` ให้แทนด้วยค่าของ MySQL ที่ใช้จริง

~~~dotenv
DATABASE_URL="mysql://practice_user:practice_password@127.0.0.1:3306/int161_mock"
DB_HOST=127.0.0.1
DB_PORT=3306
DB_USER=practice_user
DB_PASSWORD=practice_password
DB_NAME=int161_mock
~~~

- `prisma7.config.ts` ใช้ `DATABASE_URL` กับคำสั่ง CLI ที่ต้องต่อฐาน เช่น `db pull` และ `studio`
- `src/configs/prisma-client.js` ใช้ `DB_*` สร้าง `PrismaMariaDb` adapter แล้ว export ตัวแปร `prisma` ให้ service เรียก
- ถ้า MySQL ที่ใช้ซ้อมอยู่บนพอร์ต Docker `3307` ให้แก้ทั้งพอร์ตใน URL และ `DB_PORT` ถ้ารหัสผ่านมีอักขระพิเศษอย่าง `@` ให้ percent-encode ส่วนรหัสผ่านใน URL และใช้ค่าจริงใน `DB_PASSWORD`

ตรวจ schema แล้วสร้าง Client ด้วยคำสั่งนี้ `--config` ระบุชื่อไฟล์ที่ starter ใช้ [ตั้งค่า MySQL ใน Prisma 7](https://www.prisma.io/docs/orm/v7/core-concepts/supported-databases/mysql) · [คำสั่ง Prisma CLI 7](https://www.prisma.io/docs/orm/v7/reference/prisma-cli-reference)

~~~powershell
npx.cmd prisma validate --config .\prisma7.config.ts
npx.cmd prisma generate --config .\prisma7.config.ts
~~~

`validate` ตรวจไวยากรณ์และกฎของ Prisma schema ส่วน `generate` สร้างโค้ดตาม model หลังแก้ schema ให้ generate ใหม่แล้ว restart แอป การตรวจว่าต่อ MySQL ได้จริงทำได้ด้วยการลอง query ด้านล่าง

### เลือกคำสั่งตามจุดเริ่มต้น

| สถานการณ์ | คำสั่ง | สิ่งที่เกิดขึ้น |
| --- | --- | --- |
| มีตารางใน MySQL และอยากดู model ก่อน | `db pull --print` | อ่านโครงสร้างจากฐานแล้วพิมพ์ Prisma schema ให้ดูใน Terminal |
| มีตารางใน MySQL และต้องการนำโครงสร้างเข้ามา | `db pull` | อัปเดต `schema.prisma` จากฐานที่ URL ชี้อยู่ คัดลอกไฟล์เดิมไว้ก่อนเพื่อเทียบชื่อ model และ relation |
| เพิ่งแก้ model หรือเพิ่ง pull schema มา | `generate` | สร้าง Prisma Client ให้ตรงกับ schema ปัจจุบัน |
| ทดลองโครงสร้างจาก schema ในฐานพัฒนา | `db push` | ปรับโครงสร้างฐานตาม schema โดยตรง เหมาะกับการลองแบบรวดเร็ว |
| ต้องเก็บประวัติการเปลี่ยนโครงสร้างฐานพัฒนา | `migrate dev --name ชื่อการเปลี่ยนแปลง` | สร้างและลง migration จาก schema ที่แก้ ต้องมีสิทธิ์ใช้ shadow database |
| อยากเปิดหน้าดูข้อมูลจริง | `studio` | เปิด Prisma Studio สำหรับสำรวจตารางและแถวข้อมูล |

ตัวอย่างสำหรับ **ฐานที่มีตารางอยู่แล้ว** ใช้ `--print` เพื่อเช็กก่อนว่าเจอโมเดลตามที่คาด เช่น ถ้าตั้งไปที่ `int161_exam_db` จะเห็นโครงสร้างจาก `cities` และ `countries` ส่วนตัวอย่างโค้ดต่อไปใช้ฐาน `int161_mock` ซึ่งมี `products` และ `brands` [Prisma db pull](https://www.prisma.io/docs/cli/v7/db/pull)

~~~powershell
npx.cmd prisma db pull --print --config .\prisma7.config.ts
~~~

สำหรับ **ฐานซ้อมของ Mock Test** ใช้ [seed.sql](mock-practical-int161/seed.sql) เพื่อสร้างตารางและข้อมูลตัวอย่าง ถ้ามีตารางและข้อมูลครบแล้ว ให้ใช้ schema ของโจทย์และไปที่ `validate` → `generate` ได้เลย ส่วน `db push` กับ `migrate dev` ใช้ตอนตั้งใจเปลี่ยนโครงสร้างฐาน และหลังใช้คำสั่งเหล่านี้กับ Prisma 7 ให้รัน `generate` แยก [คำสั่งแก้ schema ฐานข้อมูล](https://www.prisma.io/docs/orm/v7/reference/prisma-cli-reference#db-push) · [คำสั่ง migrate dev](https://www.prisma.io/docs/orm/v7/reference/prisma-cli-reference#migrate-dev)

### ลอง query แรกโดยยังไม่ต้องเปิด Express

จาก Terminal ของ starter คัดลอกทั้งบล็อกด้านล่างไปรัน PowerShell จะอ่านไม่เกิน 3 สินค้าและปิดการเชื่อมต่อเมื่อสคริปต์จบ ส่วนแอป Express ใช้ `prisma` ตัวเดิมร่วมกันระหว่าง request

~~~powershell
@'
import { prisma } from './src/configs/prisma-client.js'

try {
  const products = await prisma.product.findMany({
    orderBy: { id: 'asc' },
    take: 3,
    select: { id: true, name: true },
  })
  console.table(products)
} finally {
  await prisma.$disconnect()
}
'@ | node --input-type=module -
~~~

ถ้าข้อมูลซ้อมลงครบ จะเห็นสินค้า ID `1n, 2n, 3n` ตัว `n` แสดงว่าค่านี้เป็น JavaScript `BigInt` เมื่อส่งผ่าน Express ของ starter ตัว JSON replacer จะจัดให้เป็น string เช่น `"1"`

## Schema

เปิด [schema.prisma ในโปรเจกต์](<C:/Users/petom/Downloads/final-exam-for-6812346789/final-exam-for-6812346789/prisma/schema.prisma>) แล้วหาโค้ดส่วนนี้

~~~prisma
generator client {
  provider = "prisma-client"
  output   = "../src/generated/prisma"
}

datasource db {
  provider = "mysql"
}
~~~

`generator` กำหนดวิธีสร้างและตำแหน่ง Client `datasource` กำหนดชนิดฐานข้อมูล ในโปรเจกต์นี้ `src/configs/prisma-client.js` เป็น JavaScript และ import `client.ts` ที่สร้างไว้ใน `src/generated/prisma` ไฟล์ generated ปัจจุบันใช้ import `.ts` อยู่แล้ว ถ้าต้องระบุรูปแบบ import ภายในไฟล์ generated ให้ชัดเจน จึงค่อยตั้ง `importFileExtension = "ts"` ในบล็อก generator [Prisma Client generator](https://www.prisma.io/docs/orm/v7/prisma-schema/overview/generators)

### อ่าน model ให้ครบสามระดับ

| ระดับ | ตัวอย่างจากโปรเจกต์ | วิธีอ่าน |
| --- | --- | --- |
| ตาราง | `model Product` กับ `@@map("products")` | โค้ดเรียก `prisma.product` ส่วน MySQL เก็บในตาราง `products` |
| คอลัมน์ | `id BigInt @id`, `name String @db.VarChar(150)` | `id` เป็น primary key ชนิด `BIGINT` และ `name` เป็นข้อความยาวได้ถึง 150 ตัว |
| คอลัมน์ที่ชื่อแตกต่าง | `brandId BigInt @map("brand_id")` | ใน JavaScript ใช้ `brandId` และ Prisma จับคู่กับ `brand_id` ใน SQL |
| ข้อบังคับ | `code String @unique(...)` | `Brand.code` ต้องไม่ซ้ำ จึงค้นด้วย `findUnique({ where: { code: 'AUR' } })` ได้ |
| Relation ฝั่งสินค้า | `brand Brand @relation(fields: [brandId], references: [id], ...)` | ค่า `Product.brandId` ชี้ไปที่ `Brand.id` ทำให้สินค้าแต่ละชิ้นมีแบรนด์หนึ่งตัว |
| Relation ฝั่งแบรนด์ | `products Product[]` | แบรนด์หนึ่งมีสินค้าได้หลายชิ้น และอาจเป็น array ว่าง |
| Index | `@@index([brandId], ...)` | มี index สำหรับคอลัมน์ที่ใช้เชื่อมแบรนด์กับสินค้า |

ตัวอย่าง `products.brand_id = 1` เชื่อมไปหา `brands.id = 1` ซึ่งมี `code = 'AUR'` ใน schema นี้ FK ต้องมีค่า ส่วน ID ของสินค้าและแบรนด์ต้องใส่เองตอน `create` เพราะทั้งสอง model ใช้ `@id` โดยไม่มีค่า default [อ่านเรื่อง Models และ attributes](https://www.prisma.io/docs/orm/v7/prisma-schema/data-model/models)

## CRUD

ตัวอย่าง JavaScript ในส่วนต่อไปใช้ `prisma` ที่ import แล้ว ถ้าเขียนในไฟล์ใหม่ใต้ `src/services/` ให้ใช้ `import { prisma } from '../configs/prisma-client.js'`

### Read — เลือกเมธอดตามจำนวนและวิธีค้น

| เมธอด | เหมาะกับ | ถ้าไม่มีข้อมูล |
| --- | --- | --- |
| `findMany` | อ่านรายการด้วย filter และการเรียง | `[]` |
| `findFirst` | เอาหนึ่งรายการจากเงื่อนไขทั่วไป ควรมี `orderBy` เมื่อต้องการกำหนดว่าแถวไหนมาก่อน | `null` |
| `findUnique` | ค้นด้วย `@id` หรือ field ที่ `@unique` | `null` |
| `findUniqueOrThrow` | ค้นด้วย unique field และให้ยก exception เมื่อหาไม่เจอ | Prisma error `P2025` |
| `count` | นับจำนวน record ที่ตรงกับ `where` | `0` |

~~~js
const product = await prisma.product.findUnique({ where: { id: 1n } })
const brand = await prisma.brand.findUnique({ where: { code: 'AUR' } })
const firstBlack = await prisma.product.findFirst({
  where: { color: 'black' },
  orderBy: { id: 'asc' },
})
~~~

### Create, Update, Delete — ลองกับแถวที่สร้างเพื่อฝึก

ตัวอย่างสามคำสั่งนี้ใช้ ID ที่ยังว่างในฐานซ้อมและทำตามลำดับ ขั้นสร้างสินค้าเชื่อมกับแบรนด์ `AUR` ที่ seed ไว้ ขั้นลบใช้ ID เดียวกับที่สร้าง

~~~js
const practiceId = 10001n

const created = await prisma.product.create({
  data: {
    id: practiceId,
    name: 'Practice Lamp',
    color: 'black',
    brand: { connect: { code: 'AUR' } },
  },
})

const updated = await prisma.product.update({
  where: { id: created.id },
  data: { color: 'white' },
})

await prisma.product.delete({ where: { id: updated.id } })
~~~

`connect` เชื่อม record ใหม่กับแบรนด์ที่มีอยู่โดยใช้ `code` ซึ่งเป็น unique field ส่วน `update` กับ `delete` ใช้ `where.id` ระบุแถวเป้าหมายชัดเจน เมธอดแบบหลายแถว เช่น `updateMany` หรือ `deleteMany` คืน `{ count }` และทำงานกับทุกแถวที่ตรง `where` จึงควรตรวจเงื่อนไขให้ตรงกลุ่มที่จะปรับ [คู่มือ CRUD](https://www.prisma.io/docs/orm/v7/prisma-client/queries/crud)

### Transaction — ใช้เมื่อหลายคำสั่งเป็นงานเดียวกัน

ถ้าต้องย้ายสินค้าออกจากแบรนด์แล้วลบแบรนด์เดิมในงานเดียว ให้ใช้ `prisma.$transaction(async (tx) => { ... })` แล้วเรียกทุกคำสั่งผ่าน `tx` เมื่อคำสั่งหนึ่งล้มเหลว การเปลี่ยนแปลงใน transaction จะถูกย้อนกลับ สำหรับการสร้าง record แม่และลูกพร้อมกัน Prisma รองรับ nested write เช่น `brand.create({ data: { ..., products: { create: [...] } } })` ซึ่งทำทั้งชุดเป็น transaction [คู่มือ Transactions](https://www.prisma.io/docs/orm/v7/prisma-client/queries/transactions)

## Filtering

จำลำดับการคิดไว้สามข้อ `where` เลือกแถว, `orderBy` เรียงแถว และ `select` เลือก field ที่จะส่งกลับ

| ต้องการอะไร | ตัวอย่างค่าใน `where` |
| --- | --- |
| สีตรงกับค่า | `{ color: 'black' }` |
| ชื่อมีคำว่า Desk | `{ name: { contains: 'Desk' } }` |
| ชื่อขึ้นต้นหรือลงท้ายด้วยข้อความ | `{ name: { startsWith: 'Desk' } }` |
| สีอยู่ในชุดที่ให้ | `{ color: { in: ['black', 'white'] } }` |
| ช่วง ID | `{ id: { gte: 2n, lte: 6n } }` |
| ต้องตรงทั้งชื่อและสี | `{ name: { contains: 'Desk' }, color: 'black' }` |
| ผ่านหนึ่งในสองเงื่อนไข | `{ OR: [{ color: 'black' }, { name: { contains: 'Travel' } }] }` |
| ตัดสีที่ระบุออก | `{ NOT: { color: 'white' } }` |

~~~js
const products = await prisma.product.findMany({
  where: {
    name: { contains: 'Desk' },
    color: 'black',
  },
  orderBy: [{ name: 'asc' }, { id: 'asc' }],
  select: { id: true, name: true },
})
~~~

`orderBy` แบบ array ใช้ลำดับแรกเป็นหลัก และใช้ `id` ตัดสินเมื่อชื่อเท่ากัน การเปรียบเทียบข้อความบน MySQL ขึ้นกับ collation ของคอลัมน์ ตัวอย่างฐานซ้อมใน `seed.sql` ใช้ `utf8mb4_unicode_ci` ซึ่งเปรียบเทียบตัวพิมพ์แบบ case-insensitive [คู่มือ Filtering และ Sorting](https://www.prisma.io/docs/orm/v7/prisma-client/queries/filtering-and-sorting)

กรณีรับ filter จาก API ให้ประกอบ `where` จากค่าที่ผ่าน Zod เช่นเริ่ม `const where = {}` แล้วเติม `where.color = color` เมื่อส่งสีมา วิธีนี้ช่วยให้กรณีไม่ส่ง filter กับกรณีส่งค่าผิดกฎมีพฤติกรรมชัดเจน ค่า `null` ใช้ค้นค่าที่เก็บเป็น NULL ใน field ที่รองรับ NULL ส่วน field ในตัวอย่าง `Product` เป็น required

## Relations

ใน model นี้ `Product → Brand` เป็น **to-one** จึงคืน `brand` เป็น object ส่วน `Brand → Product` เป็น **to-many** จึงคืน `products` เป็น array ความสัมพันธ์ทั้งสองฝั่งอ้าง foreign key เดียวกัน

### เลือก field จาก relation

ใช้ `include: { brand: true }` เมื่อต้องการ scalar fields ทั้งหมดของ `Product` พร้อม object แบรนด์ ใช้ nested `select` เมื่อต้องการกำหนดรูปข้อมูลที่ API ส่งออก เช่น เอาเฉพาะ `code` กับ `name` ของแบรนด์

~~~js
const product = await prisma.product.findUnique({
  where: { id: 1n },
  select: {
    id: true,
    name: true,
    color: true,
    brand: { select: { code: true, name: true } },
  },
})
~~~

ใน query object ระดับเดียวกันเลือก `select` หรือ `include` อย่างใดอย่างหนึ่ง ภายใน relation สามารถมี nested `select` ได้ [คู่มือ Relation Queries](https://www.prisma.io/docs/orm/v7/prisma-client/queries/relation-queries)

### กรองแถวหลักด้วยข้อมูลใน relation

ฝั่ง to-one ใช้ `is` หรือ `isNot` เช่น เลือกเฉพาะสินค้าของแบรนด์ที่มีโค้ด `AUR`

~~~js
const products = await prisma.product.findMany({
  where: { brand: { is: { code: 'AUR' } } },
  select: { id: true, name: true },
})
~~~

ฝั่ง to-many ใช้ `some`, `every` หรือ `none` เช่น เมื่อค้น `prisma.brand.findMany()` ให้ใช้ operator ใต้ `where.products`

| เป้าหมาย | ค่าใน `where.products` |
| --- | --- |
| มีสินค้าสีดำอย่างน้อยหนึ่งชิ้น | `{ some: { color: 'black' } }` |
| ไม่มีสินค้าสีดำ | `{ none: { color: 'black' } }` |
| ไม่มีสินค้าเลย | `{ none: {} }` |
| สินค้าทุกชิ้นเป็นสีดำ รวมแบรนด์ที่ไม่มีสินค้า | `{ every: { color: 'black' } }` |
| มีสินค้าอย่างน้อยหนึ่งชิ้น และทุกชิ้นเป็นสีดำ | `{ some: {}, every: { color: 'black' } }` |

### ตำแหน่งของ `where` เปลี่ยนผลลัพธ์อย่างไร

~~~js
const brands = await prisma.brand.findMany({
  where: { products: { some: { color: 'black' } } },
  select: {
    name: true,
    products: {
      where: { color: 'black' },
      select: { id: true, name: true },
    },
  },
})
~~~

`where` ชั้นนอกเลือก **แบรนด์** ที่มีสินค้าสีดำ ส่วน `where` ภายใน `products` เลือก **รายการสินค้าที่จะแสดง** ด้วย seed ชุดนี้จะได้ Aurora กับ Nova พร้อมสินค้าสีดำของแต่ละแบรนด์ ถ้าเอา `where` ชั้นนอกออก Orbit ก็จะอยู่ในผลลัพธ์พร้อม `products: []`

## Pagination

### Offset pagination สำหรับหน้าที่เลือกเลขหน้าได้

หน้าแรกเริ่มจาก `1` ใช้ `skip = (page - 1) * limit` และ `take = limit` สำหรับ `findMany` ใช้ `count({ where })` ด้วยตัวกรองเดียวกันเพื่อหาจำนวนทั้งหมด

~~~js
const page = 2
const limit = 2
const where = {
  name: { contains: 'Desk' },
  color: 'black',
  brand: { is: { code: 'AUR' } },
}

const [data, total] = await Promise.all([
  prisma.product.findMany({
    where,
    orderBy: { id: 'asc' },
    skip: (page - 1) * limit,
    take: limit,
    select: {
      id: true,
      name: true,
      color: true,
      brand: { select: { code: true, name: true } },
    },
  }),
  prisma.product.count({ where }),
])

const totalPages = Math.ceil(total / limit)
const pagination = {
  page,
  size: limit,
  total,
  totalPages,
  hasNextPage: page < totalPages,
  hasPrevPage: page > 1,
}
~~~

ตามข้อมูลซ้อม กรองและเรียงแล้วได้ `[1, 2, 6, 10]` หน้า 2 ข้าม 2 แถว จึงได้ `[6, 10]` ค่า `total` ยังเป็น `4` และ `totalPages` เป็น `2`

- เรียงด้วย key ที่ให้ลำดับแน่นอน เช่น `id` ถ้าเรียงตาม `name` ให้ต่อ `id` เป็นตัวตัดสินเมื่อชื่อซ้ำ
- หน้าเกินช่วงจะได้ `data: []` ส่วน `total` ยังเป็นจำนวนแถวที่ผ่าน filter โจทย์นี้ให้ `totalPages = 0` เมื่อไม่มีผลค้นหา
- `Promise.all` คืนผลจากสองคำสั่ง ถ้าแอปมีการแก้ข้อมูลพร้อมกันและต้องการให้รายการกับยอดรวมอ่านจาก snapshot เดียวกัน ให้ใช้ transaction พร้อม isolation level ที่เหมาะกับฐานข้อมูล [Prisma Transactions](https://www.prisma.io/docs/orm/v7/prisma-client/queries/transactions)

### Cursor pagination สำหรับโหลดหน้าถัดไป

ใช้ `id` สุดท้ายของหน้าปัจจุบันเป็น `cursor` คู่กับ `orderBy: { id: 'asc' }` และ `skip: 1` เพื่อข้าม record ที่แสดงไปแล้ว ตัวอย่างนี้ดึงเพิ่มหนึ่งแถวเพื่อตรวจว่ามีหน้าถัดไป ก่อนส่งข้อมูลตามจำนวนที่ขอ

~~~js
async function loadNextProducts({ afterId, limit }) {
  // afterId เป็น BigInt หลัง validation หรือ undefined สำหรับหน้าแรก
  const cursorOptions = afterId === undefined
    ? {}
    : { cursor: { id: afterId }, skip: 1 }

  const rows = await prisma.product.findMany({
    ...cursorOptions,
    take: limit + 1,
    orderBy: { id: 'asc' },
    select: { id: true, name: true },
  })

  const data = rows.slice(0, limit)
  const hasNextPage = rows.length > limit
  const nextCursor = hasNextPage ? data.at(-1).id.toString() : null
  return { data, nextCursor }
}
~~~

ตรวจ `limit` ให้เป็นจำนวนเต็มบวกก่อนเรียกฟังก์ชัน ใช้ filter และลำดับเดิมทุกครั้งที่ขอหน้าถัดไป เลือก offset สำหรับ UI ที่ผู้ใช้กระโดดไปเลขหน้าโดยตรง และเลือก cursor สำหรับ UI ที่ขอข้อมูลต่อจากแถวล่าสุด เช่น feed หรือปุ่ม Load more [คู่มือ Pagination](https://www.prisma.io/docs/orm/v7/prisma-client/queries/pagination)

## Express integration

ใช้ request `GET /api/products?page=2&limit=2&color=black` เพื่อไล่ว่าข้อมูลเปลี่ยนรูปตรงไหน

| ชั้น | รับอะไร | ส่งต่ออะไร |
| --- | --- | --- |
| `app-for-6812346789.js` | URL เต็ม | ส่ง prefix `/api/products` เข้า product router |
| `validate({ query: mockProductQuerySchema })` | `req.query` เช่น `page: '2'` | `res.locals.input.query` มี `page: 2` และ `limit: 2` แล้ว |
| `product-service.js` | query ที่ตรวจแล้ว | สร้าง `where`, `skip`, `take` แล้วคืน `{ data, pagination }` |
| `api-response.js` | `data` กับ `{ page, size, totalItems }` | ส่ง JSON ที่มี `total`, `totalPages` และ flags ของหน้า |
| `error-handler.js` | exception ที่ route ส่งต่อ | ส่ง status และ JSON error ตามชนิดความผิดพลาด |

ตัวอย่าง route รายการจากโครงของโปรเจกต์

~~~js
router.get('/', validate({ query: mockProductQuerySchema }), async (_req, res) => {
  const { data, pagination } = await listProducts(res.locals.input.query)
  return apiResponse(res, data, pagination)
})
~~~

สำหรับ route `/:id` ใช้ `idParamsSchema` ซึ่งแปลงจาก string เป็น `BigInt` ก่อนค้น แล้วเลือกพฤติกรรมตามเมธอด `findUnique` ให้ `null` เพื่อให้คุณตัดสินใจใน service หรือ `findUniqueOrThrow` ให้ Prisma ส่ง exception `P2025` เข้า handler ที่มีอยู่ วาง `app.use(errorHandler)` หลังการ mount router เพื่อรับ error จาก async handler ของ Express 5 [คู่มือไล่โค้ดจริง](mock-practical-int161/implementation-walkthrough.md) · [Express Error Handling](https://expressjs.com/en/guide/error-handling/)

| กรณี | โค้ดและการตอบใน starter |
| --- | --- |
| `page=0`, `limit=51` หรือ `id=abc` | validation ตอบ `400 VALIDATION_FAILED` ก่อนเรียกฐาน |
| `id=999` มีรูปแบบถูก แต่ไม่มีสินค้า | `findUniqueOrThrow` โยน `P2025` แล้ว handler ตอบ `404 NOT_FOUND` |
| เพิ่มค่า unique ที่ซ้ำ | `P2002` แล้ว handler ตอบ `409 UNIQUE_CONFLICT` |
| ขัด foreign key เช่น ลบแบรนด์ที่ยังมีสินค้าอ้าง | `P2003` แล้ว handler ตอบ `409 RELATION_CONFLICT` |

รหัสสถานะในตารางมาจาก implementation ของ starter ส่วนรหัส `P...` มาจาก Prisma [อ้างอิง Prisma Error Codes](https://www.prisma.io/docs/orm/v7/reference/error-reference)

เมื่อ MySQL พร้อมแล้ว ใช้ `node .\src\app-for-6812346789.js` เปิดแอปและรัน [checks.http ใน WebStorm](<C:/Users/petom/Downloads/final-exam-for-6812346789/final-exam-for-6812346789/checks.http>) เริ่มจากคำขอรายการแบบ default ต่อด้วย filter + page 2 และแยกทดสอบกรณี `400` กับ `404`

## Troubleshooting

| อาการ | ตรวจจากจุดนี้ |
| --- | --- |
| หา `generated/prisma/client.ts` ไม่เจอ | ตรวจ `output` ใน `generator` ให้ตรงกับ import ใน adapter แล้วรัน `prisma generate --config .\prisma7.config.ts` |
| Prisma Client import ไฟล์ `.js` ภายใน แต่ output เป็น `.ts` | ตรวจไฟล์ generated ตั้ง `importFileExtension = "ts"` เมื่อต้องการให้ import ตรงกับไฟล์ที่ Node ใช้ แล้ว generate ใหม่ |
| CLI แจ้งต่อฐานไม่ได้ | ตรวจว่า MySQL เปิดอยู่ และ `DATABASE_URL` ระบุ host, port, database และข้อมูลล็อกอินถูกชุด ดูโครงสร้างด้วย `db pull --print` |
| CLI ทำงานได้ แต่ API ต่อฐานไม่ได้ | ตรวจ `DB_*` ที่ adapter อ่านใน `prisma-client.js` รวมถึง terminal ที่ใช้รันแอปและค่าใน `.env` |
| Prisma แจ้งไม่มี table หรือ column | ตรวจว่า CLI และ runtime ชี้ฐานเดียวกัน เทียบชื่อใน MySQL กับ `@@map` และ `@map` ถ้าแก้ schema แล้วให้ generate ใหม่ |
| `Unknown argument` ใน query | เช็กชื่อ field ตาม Prisma model เช่น `brandId` และเช็กว่ารันด้วย Prisma Client ที่สร้างจาก schema ฉบับล่าสุด |
| `Do not know how to serialize a BigInt` | ใน Express ให้เช็ก JSON replacer ของ starter ถ้าเขียน standalone script ใช้ `console.dir` หรือแปลง ID เป็น string ก่อน `JSON.stringify` |
| `total` มากกว่าที่คาด | เทียบ `where` ใน `findMany` กับ `count` และตรวจว่า `skip` กับ `take` อยู่เฉพาะคำสั่งดึงรายการ |
| `hasNextPage` กลับด้าน | ใช้ `page < totalPages` และทดสอบทั้งหน้าแรกกับหน้าสุดท้าย |
| ได้ HTML เมื่อขอ ID ที่ไม่มี | เช็กว่า `errorHandler` ถูก mount หลัง router แล้ว และ route `await` หรือคืน Promise จาก service |

### ทบทวนกับข้อมูลซ้อม

1. ใช้ `findMany` เอาสินค้าสีดำของ NOV และคืนแค่ ID กับชื่อ ควรได้ ID `4` กับ `7` เมื่อเรียงตาม ID
2. เอาแบรนด์ที่มีสินค้าสีขาวอย่างน้อยหนึ่งชิ้น ควรได้ AUR กับ ORB ลองเขียนให้ผลลัพธ์แต่ละแบรนด์แสดงเฉพาะสินค้าสีขาวด้วย
3. ลองส่ง `page=0` กับ `id=999` อธิบายให้ได้ว่าคำขอแรกหยุดที่ Zod และคำขอหลังไปถึง Prisma ก่อนเข้า exception handler

อ่านคู่กับ [สไลด์ Prisma ORM](<C:/Users/petom/Documents/Focus/Module 3/Backend/Materials/08-INT161-prisma-orm.pdf>) และ [สไลด์ Filtering กับ Pagination](<C:/Users/petom/Documents/Focus/Module 3/Backend/Materials/13-INT161-prisma-filtering-and-pagination.pdf>) แล้วลองทำ [Mock Test ภาคปฏิบัติ](mock-practical-int161/mock-test.md) โดยใช้คู่มือนี้เปิดค้นคำสั่ง
