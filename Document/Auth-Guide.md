# คู่มือทำ Authentication และ Authorization สำหรับ Backend INT161

คู่มือค้นตามโจทย์พร้อมตัวอย่าง JavaScript สำหรับ Express 5, Prisma 7, MySQL และ Zod 4 แบบเดียวกับ starter ของคุณ ตัวอย่างหลักให้ API ออก **JWT access token** เอง แล้วฝึกต่อยอดไปถึงสิทธิ์ตามเจ้าของข้อมูล, Refresh Token และ Keycloak

## Triage

เมื่อได้โจทย์ ให้ขีดเส้นใต้ **ใครเรียก**, **ใช้หลักฐานอะไรยืนยันตัวตน**, **ใครออก token**, **เข้าถึง resource ตัวไหนได้** และ **ต้องตอบอะไรเมื่อไม่ผ่าน** แล้วเปิดส่วนที่ตรงกับเงื่อนไข

| คำในโจทย์ | สิ่งที่ต้องทำ | เปิดดู |
| --- | --- | --- |
| สมัครด้วย email และ password | Validate body, hash password แล้วสร้าง User | [Register และ Login](#register-and-login) |
| Login สำเร็จให้คืน Bearer token | ตรวจ password และออก access token ที่มีอายุ | [Register และ Login](#register-and-login) · [JWT](#jwt) |
| Route นี้ให้เฉพาะผู้ที่ล็อกอิน | อ่าน Bearer header, verify JWT แล้วใส่ `req.user` | [Protect routes](#protect-routes) |
| เฉพาะ `ADMIN` หรือ `TEACHER` | วาง Role-Based Authorization ต่อจาก Authentication | [Protect routes](#protect-routes) |
| อ่านหรือแก้ได้เฉพาะของตัวเอง | กรอง `ownerId` จากตัวตนที่ verify แล้ว | [Ownership และ Permissions](#ownership-and-permissions) |
| Token หมดอายุแล้วให้ต่ออายุหรือ logout | ออกแบบ Refresh Token, rotation และการเพิกถอน session | [Refresh และ Logout](#refresh-and-logout) |
| โจทย์ให้ issuer, audience, Keycloak หรือ JWKS | Verify access token ที่ IdP ออกให้ด้วย public key | [Keycloak](#keycloak) |
| ลืมรหัสผ่าน, MFA, session หรือ API key | เลือกหลักฐานและสถานะที่ต้องจัดเก็บเพิ่ม | [โจทย์ต่อยอด](#more-patterns) |
| ต้องเทสว่าใครผ่าน ใครไม่ผ่าน | ทดลอง HTTP status และ response body | [Test in WebStorm](#test-in-webstorm) |
| เจอ `401`, `403`, `429` หรือ login ไม่ได้ | ไล่จาก HTTP header ไปจนถึงฐานและ token config | [Troubleshooting](#troubleshooting) |

### แยกให้ได้ว่าต้องเขียน Auth แบบไหน

| รูปแบบ | ใช้เมื่อไหร่ | ฝั่ง API ต้องทำอะไร |
| --- | --- | --- |
| JWT ที่ API ออกเอง | โจทย์ให้ทำ login และกำหนด Bearer token | เก็บ password hash, ออก token และ verify token ใน route ที่ป้องกัน |
| JWT จาก IdP เช่น Keycloak | โจทย์ให้ token จากระบบกลาง | Verify ด้วย issuer, audience และ key ของ IdP แล้วใช้ claims ตามกติกา |
| Server-side session | โจทย์กำหนด session cookie สำหรับเว็บ | สร้าง session ID แบบสุ่ม เก็บ session บน server ส่งผ่าน cookie และลบ session เมื่อ logout |
| API key | โจทย์ให้บริการภายนอกเรียก API ด้วย key | ตรวจ key และ scope ของบริการ รองรับการหมุนหรือเพิกถอน key |

**Authentication** ตอบว่า *ใครกำลังเรียก* ส่วน **Authorization** ตอบว่า *คนนี้ทำอะไรกับ resource นี้ได้* การตรวจ role เป็นเพียงหนึ่งในวิธีตัดสินสิทธิ์ สไลด์ INT161 หน้า 22–27 มีตัวอย่าง flow และ middleware [สไลด์ Auth ในคาบ](<C:/Users/petom/Documents/Focus/Module 3/Backend/Materials/10-INT161-Auth.pdf>)

## Setup

ทำในสำเนา starter สำหรับฝึก Auth โดยสร้างฐาน MySQL ว่างชื่อ `int161_auth_lab` แล้วให้ทั้ง `DATABASE_URL` และ `DB_NAME` ใน `.env` ชี้มาที่ฐานนี้ ใช้ host, port, user และ password ให้ตรงกับ MySQL ที่เปิดอยู่ ดูวิธีตั้งค่าฐานได้ใน [คู่มือ Prisma](Prisma-Guide-INT161.md#setup)

ติดตั้งแพ็กเกจในโฟลเดอร์ที่มี `package.json` [คู่มือ Argon2 สำหรับ Node.js](https://github.com/ranisalt/node-argon2) · [คู่มือ jose](https://github.com/panva/jose) · [ตัวเลือก Express Rate Limit](https://express-rate-limit.mintlify.app/reference/configuration)

~~~powershell
npm.cmd install jose@6 argon2 express-rate-limit@8
~~~

### เพิ่ม model ผู้ใช้

เพิ่มบล็อกนี้ท้าย `prisma/schema.prisma` รักษา generator, datasource และ model ที่ starter ใช้อยู่

~~~prisma
enum Role {
  USER
  ADMIN
}

model User {
  id           BigInt   @id @default(autoincrement())
  email        String   @unique @db.VarChar(254)
  passwordHash String   @db.VarChar(255)
  role         Role     @default(USER)
  active       Boolean  @default(true)
  createdAt    DateTime @default(now())

  @@map("auth_users")
}
~~~

- `email @unique` ให้ MySQL บังคับอีเมลไม่ซ้ำ แม้สอง request สมัครพร้อมกัน
- `passwordHash` เก็บผล Argon2id ซึ่งมี salt และพารามิเตอร์ให้ไลบรารีใช้ตรวจกลับ
- `role @default(USER)` ให้ server กำหนดสิทธิ์เริ่มต้น การตั้งเป็น `ADMIN` ทำผ่านผู้ดูแลหรือข้อมูลซ้อมที่ควบคุมเอง
- `active` ให้ middleware ตรวจสถานะล่าสุดของบัญชีทุกครั้งที่เข้า protected route

สร้างตารางจาก schema ในฐาน Auth ที่เพิ่งสร้าง แล้ว generate Prisma Client

~~~powershell
npx.cmd prisma validate --config .\prisma7.config.ts
npx.cmd prisma db push --config .\prisma7.config.ts
npx.cmd prisma generate --config .\prisma7.config.ts
~~~

### ตั้ง JWT secret และปิด log ที่มีรหัสผ่าน

สร้าง secret แบบสุ่มขนาด 32 ไบต์ด้วยคำสั่งนี้ แล้วเก็บค่าที่ได้ไว้ใน `.env` ของสำเนาฝึก

~~~powershell
node -e "console.log(require('node:crypto').randomBytes(32).toString('base64url'))"
~~~

~~~dotenv
JWT_SECRET_BASE64URL=<ใส่ค่าที่สร้างจากคำสั่งด้านบน>
JWT_ISSUER=int161-auth-lab
JWT_AUDIENCE=int161-auth-api
~~~

ใน `src/middlewares/validate.js` ลบบรรทัด `console.log(res.locals.input)` เพราะข้อมูลที่ parse แล้วจะรวม password จาก Register และ Login ให้เก็บบรรทัด `res.locals.input = result.data` และ `next()` ตามเดิม

ใน `src/middlewares/error-handler.js` ลบ `console.log(err)` แบบเต็ม ถ้าต้องใช้ log ให้บันทึกเฉพาะข้อมูลจำเป็น เช่น status, error code และ request ID ปรับส่วนที่สร้าง `message` ให้ส่งข้อความทั่วไปเมื่อ status ตั้งแต่ `500` ขึ้นไป

~~~js
const message = statusCode >= 500
  ? 'An unexpected error occurred'
  : (err.message || 'Request failed')
~~~

ค่าจาก `JWT_SECRET_BASE64URL` ใช้ทั้ง sign และ verify ใน lab แบบ HS256 ให้เก็บใน environment หรือ secret manager ของแต่ละระบบ HTTP ของ WebStorm ใช้ credential ตัวอย่างบนเครื่อง ส่วนการส่ง password และ token ในระบบที่เปิดให้คนอื่นใช้งานใช้ HTTPS [OWASP Authentication](https://cheatsheetseries.owasp.org/cheatsheets/Authentication_Cheat_Sheet.html) · [แนวปฏิบัติ JWT](https://www.rfc-editor.org/rfc/rfc8725)

## Register and Login

### ไฟล์ `src/schemas/auth-schema.js`

แยก schema สองอันเพราะ Register กำหนดกฎให้รหัสผ่านใหม่ ส่วน Login รับรหัสผ่านที่ผู้ใช้พยายามใช้ตรวจตัวตน ตัวอย่างเก็บ email เป็นตัวพิมพ์เล็กตามนโยบายของ lab และเก็บ password ตามที่ผู้ใช้พิมพ์

~~~js
import { z } from 'zod'

const email = z.string().trim().max(254).pipe(z.email())
  .transform(value => value.toLowerCase())

export const registerSchema = z.strictObject({
  email,
  password: z.string().min(15).max(256),
})

export const loginSchema = z.strictObject({
  email,
  password: z.string().min(1).max(256),
})
~~~

`z.strictObject` จะปฏิเสธ field ที่อยู่นอก contract เช่น `role` ใน body สมัครสมาชิก ส่วน `validate({ body: registerSchema })` นำผลที่ผ่านแล้วไปไว้ใน `res.locals.input.body` ให้ route ใช้

### ไฟล์ `src/auth/passwords.js`

ใช้ Argon2id โดยไลบรารีจัดการ salt ให้แต่ละรหัสผ่าน `verify` รับ hash ที่เก็บในฐานเป็นอาร์กิวเมนต์แรก แล้วรับรหัสผ่านที่ลองเข้าสู่ระบบเป็นอาร์กิวเมนต์ที่สอง [OWASP Password Storage](https://cheatsheetseries.owasp.org/cheatsheets/Password_Storage_Cheat_Sheet.html)

~~~js
import { randomBytes } from 'node:crypto'
import * as argon2 from 'argon2'

export function hashPassword(password) {
  return argon2.hash(password, {
    type: argon2.argon2id,
    memoryCost: 19456,
    timeCost: 2,
    parallelism: 1,
  })
}

export function verifyPassword(passwordHash, password) {
  return argon2.verify(passwordHash, password)
}

export const dummyPasswordHash = await hashPassword(
  randomBytes(32).toString('base64url'),
)
~~~

`dummyPasswordHash` สร้างครั้งเดียวเมื่อโหลดโมดูล ใช้เวลา verify แม้หา email ไม่เจอ จึงช่วยลดความต่างของงานระหว่างกรณีหา user ไม่เจอกับกรอกรหัสผ่านผิด ทั้งสองกรณีใช้ข้อความตอบกลับเดียวกัน

### ไฟล์ `src/routes/auth-route.js`

บล็อกนี้เรียกฟังก์ชันจาก `JWT` และ `Protect routes` ซึ่งอยู่ในหัวข้อถัดไป Rate limit อยู่ก่อนขั้น hash หรือ verify จึงจำกัดจำนวนครั้งที่ request เข้าไปทำงานหนัก ค่าในตัวอย่างคือ 15 request ต่อ IP ใน 15 นาที ใช้ store ในหน่วยความจำสำหรับ lab ถ้ารันหลาย instance ให้ใช้ store ร่วมและตั้ง rate limit ตามบัญชีควบคู่ด้วย

~~~js
import express from 'express'
import { rateLimit } from 'express-rate-limit'
import { prisma } from '../configs/prisma-client.js'
import { AppError } from '../middlewares/error-handler.js'
import { validate } from '../middlewares/validate.js'
import { authenticate } from '../middlewares/auth.js'
import { loginSchema, registerSchema } from '../schemas/auth-schema.js'
import { dummyPasswordHash, hashPassword, verifyPassword } from '../auth/passwords.js'
import { ACCESS_TOKEN_TTL, signAccessToken } from '../auth/tokens.js'

const router = express.Router()
const credentialLimiter = rateLimit({
  windowMs: 15 * 60 * 1000,
  limit: 15,
  standardHeaders: 'draft-8',
  legacyHeaders: false,
  message: { success: false, error: { code: 'TOO_MANY_ATTEMPTS' } },
})

router.post('/register', credentialLimiter, validate({ body: registerSchema }), async (_req, res) => {
  const { email, password } = res.locals.input.body
  const passwordHash = await hashPassword(password)

  let user
  try {
    user = await prisma.user.create({
      data: { email, passwordHash },
      select: { id: true, email: true, role: true },
    })
  } catch (error) {
    if (error.code === 'P2002') throw new AppError(409, 'อีเมลนี้ใช้สมัครไม่ได้')
    throw error
  }

  return res.status(201).json({ success: true, data: user })
})

router.post('/login', credentialLimiter, validate({ body: loginSchema }), async (_req, res) => {
  const { email, password } = res.locals.input.body
  const user = await prisma.user.findUnique({
    where: { email },
    select: { id: true, active: true, passwordHash: true },
  })
  const correctPassword = await verifyPassword(
    user?.passwordHash ?? dummyPasswordHash,
    password,
  )

  if (!user?.active || !correctPassword) {
    throw new AppError(401, 'อีเมลหรือรหัสผ่านไม่ถูกต้อง')
  }

  const accessToken = await signAccessToken(user.id)
  res.set('Cache-Control', 'no-store')
  return res.status(200).json({
    accessToken,
    tokenType: 'Bearer',
    expiresIn: ACCESS_TOKEN_TTL,
  })
})

router.get('/me', authenticate, (req, res) => {
  res.set('Cache-Control', 'no-store')
  return res.json({ success: true, data: req.user })
})

export default router
~~~

**Register** เอาผล hash ไปเขียนฐาน และใช้ `select` ให้ response มีเฉพาะ ID, email และ role **Login** อ่าน hash มาใช้ภายใน route และส่งออกเฉพาะข้อมูล token การตอบ `409` สำหรับอีเมลซ้ำเป็นกติกาของ lab ถ้าโจทย์เป็นระบบสมัครสมาชิกสาธารณะและต้องปกปิดว่ามีบัญชีใดอยู่แล้ว ให้ใช้ข้อความและสถานะตอบกลับที่เหมือนกันผ่านขั้นยืนยันอีเมล [OWASP Authentication Responses](https://cheatsheetseries.owasp.org/cheatsheets/Authentication_Cheat_Sheet.html#authentication-responses)

## JWT

JWT แบบ signed ที่ใช้ใน lab มี `header.payload.signature` ส่วน header และ payload อ่านได้จาก Base64URL ลายเซ็นใช้ตรวจว่า token มาจากผู้ถือ key ที่เชื่อถือได้และข้อมูลยังตรงกับตอนลงนาม ใส่ข้อมูลใน claims เฉพาะที่ API ต้องใช้

| Claim | อ่านว่าอะไร | ตัวอย่างใน lab |
| --- | --- | --- |
| `sub` | ตัวตนที่ token อ้างถึง | `String(user.id)` |
| `iss` | ผู้ออก token ที่ API ไว้ใจ | `int161-auth-lab` |
| `aud` | บริการที่ token ออกให้ | `int161-auth-api` |
| `iat` | เวลาออก token แบบ Unix time หน่วยวินาที | `now` |
| `exp` | เวลาที่ token หมดอายุ | `now + 900` |
| `nbf` | เวลาเริ่มใช้ token ถ้า issuer กำหนด | ใช้ในโจทย์ที่กำหนดเวลาเริ่มใช้ |
| `jti` | ค่า ID ของ token แต่ละใบ ถ้า issuer กำหนด | ใช้ระบุ token สำหรับเพิกถอนแบบเจาะจงเมื่อระบบเก็บสถานะ |
| `token_use` | Claim ที่ lab นิยามเอง | `access` |

**HS256** ใช้ shared secret เดียวในการ sign และ verify เหมาะกับ lab ที่ API เดียวทำทั้งสองหน้าที่ **RS256** ใช้ private key สำหรับ sign และ public key สำหรับ verify เหมาะกับโจทย์ที่ Auth Server ออก token ให้หลายบริการ [JWT ใน RFC 7519](https://www.rfc-editor.org/rfc/rfc7519) · [แนวปฏิบัติ JWT](https://www.rfc-editor.org/rfc/rfc8725)

### ไฟล์ `src/auth/tokens.js`

~~~js
import 'dotenv/config'
import { SignJWT, jwtVerify } from 'jose'

const encodedKey = process.env.JWT_SECRET_BASE64URL ?? ''
const key = Buffer.from(encodedKey, 'base64url')
const issuer = process.env.JWT_ISSUER
const audience = process.env.JWT_AUDIENCE

if (key.length !== 32 || key.toString('base64url') !== encodedKey || !issuer || !audience) {
  throw new Error('Set a 32-byte JWT secret, JWT_ISSUER, and JWT_AUDIENCE')
}

export const ACCESS_TOKEN_TTL = 15 * 60

export function signAccessToken(userId) {
  const now = Math.floor(Date.now() / 1000)
  return new SignJWT({ token_use: 'access' })
    .setProtectedHeader({ alg: 'HS256', typ: 'JWT' })
    .setSubject(userId.toString())
    .setIssuer(issuer)
    .setAudience(audience)
    .setIssuedAt(now)
    .setExpirationTime(now + ACCESS_TOKEN_TTL)
    .sign(key)
}

export async function verifyAccessToken(token) {
  const { payload } = await jwtVerify(token, key, {
    algorithms: ['HS256'],
    typ: 'JWT',
    issuer,
    audience,
    requiredClaims: ['sub', 'iat', 'exp', 'token_use'],
    maxTokenAge: '15m',
    clockTolerance: 5,
  })
  return payload
}
~~~

API กำหนด algorithm, issuer และ audience ที่ยอมรับจาก config ของตนเอง `jwtVerify` ตรวจทั้งลายเซ็นและ claims ที่ระบุ แล้ว middleware จึงตรวจ `token_use` กับรูปแบบ `sub` ต่อ การ decode อย่างเดียวมีไว้ดูข้อมูลตอนอ่านโจทย์หรือ debug การให้สิทธิ์ใช้ข้อมูลที่ผ่าน verification [ตัวเลือก jwtVerify ของ jose](https://github.com/panva/jose/blob/main/docs/jwt/verify/interfaces/JWTVerifyOptions.md)

## Protect routes

### ไฟล์ `src/middlewares/auth.js`

ใน lab นี้ token เก็บ ID ผู้ใช้ เมื่อ verify ผ่านแล้วค่อยอ่าน role และสถานะบัญชีล่าสุดจาก MySQL การเปลี่ยน role หรือปิดบัญชีจึงมีผลกับ request ถัดไป ในสไลด์ยังมีตัวอย่างเก็บ roles ไว้ใน token ที่ issuer ลงนาม ซึ่งใช้ลดการอ่านฐานต่อ request ได้เมื่อระบบยอมรับว่าค่า role อาจเก่าจนกว่า token จะหมดอายุ

~~~js
import { errors } from 'jose'
import { prisma } from '../configs/prisma-client.js'
import { idSchema } from '../schemas/common-schema.js'
import { verifyAccessToken } from '../auth/tokens.js'
import { AppError } from './error-handler.js'

function rejectBearer(res, invalid = false) {
  const challenge = invalid ? 'Bearer error="invalid_token"' : 'Bearer'
  res.set('WWW-Authenticate', challenge)
  return res.status(401).json({
    success: false,
    error: { code: 'UNAUTHORIZED', message: 'กรุณาเข้าสู่ระบบ' },
  })
}

export async function authenticate(req, res, next) {
  const header = req.get('Authorization')
  const token = header?.match(/^Bearer +([^\s,]+)$/i)?.[1]
  if (!token) return rejectBearer(res, Boolean(header))

  let payload
  try {
    payload = await verifyAccessToken(token)
  } catch (error) {
    if (error instanceof errors.JOSEError) return rejectBearer(res, true)
    throw error
  }

  const id = idSchema.safeParse(payload.sub)
  if (typeof payload.sub !== 'string' || !id.success || payload.token_use !== 'access') {
    return rejectBearer(res, true)
  }

  const user = await prisma.user.findUnique({
    where: { id: id.data },
    select: { id: true, email: true, role: true, active: true },
  })

  if (!user?.active) return rejectBearer(res, true)
  req.user = { id: user.id, email: user.email, role: user.role }
  return next()
}

export function authorize(...allowedRoles) {
  return (req, res, next) => {
    if (!req.user) return rejectBearer(res)
    if (!allowedRoles.includes(req.user.role)) {
      throw new AppError(403, 'สิทธิ์ไม่เพียงพอ')
    }
    return next()
  }
}
~~~

`try/catch` ใน `authenticate` ครอบเฉพาะการ verify token ฐานข้อมูลอยู่ถัดออกมา เมื่อ Prisma ล้มเหลวจึงไปเข้า exception handler ตามจริง ตัวอย่างแยกเหตุขัดข้องของระบบออกจากกรณี `401` ที่เกิดจากหลักฐานยืนยันตัวตน

### ต่อ route เข้ากับ app

ใน `src/app-for-6812346789.js` เพิ่ม import ที่หัวไฟล์

~~~js
import authRoute from './routes/auth-route.js'
import { authenticate, authorize } from './middlewares/auth.js'
~~~

เพิ่มการ mount ก่อน `app.use(errorHandler)`

~~~js
app.use('/api/auth', authRoute)

app.get('/api/admin/ping', authenticate, authorize('ADMIN'), (_req, res) => {
  return res.json({ success: true, data: 'admin ok' })
})
~~~

อ่านจากซ้ายไปขวา `authenticate` สร้าง `req.user` จากข้อมูลที่ตรวจแล้ว `authorize('ADMIN')` ตรวจ role และ handler ทำงานเมื่อผ่านทั้งคู่ บัญชีที่ล็อกอินแล้วแต่มี role `USER` จะได้ `403` ส่วน request ที่ไม่มี token ที่ใช้ได้จะได้ `401` [Bearer Token Usage ใน RFC 6750](https://www.rfc-editor.org/rfc/rfc6750)

~~~mermaid
flowchart LR
  A["Login: email + password"] --> B["Argon2 verify"]
  B --> C["ออก Access JWT"]
  C --> D["Request: Bearer token"]
  D --> E{"authenticate"}
  E -->|"ยืนยันไม่ได้"| X["401"]
  E -->|"ได้ req.user"| F{"role / owner / permission"}
  F -->|"ขาดสิทธิ์"| Y["403 หรือตอบ 404 ตามโจทย์"]
  F -->|"ผ่าน"| G["Controller / Service"]
~~~

## Ownership and permissions

**โจทย์บอกว่าเปิดได้เฉพาะรายการของตัวเอง** ให้ใส่เงื่อนไข owner ลงใน query เลย สมมติโจทย์เพิ่ม model `Order` ที่มี `ownerId BigInt` และให้ตอบ `404` เมื่อมองไม่เห็นรายการ

~~~js
app.get('/api/orders/:id', authenticate, validate({ params: idParamsSchema }), async (req, res) => {
  const { id } = res.locals.input.params
  const order = await prisma.order.findFirst({
    where: { id, ownerId: req.user.id },
  })

  if (!order) throw new AppError(404, 'ไม่พบรายการ')
  return res.json({ success: true, data: order })
})
~~~

ในตัวอย่างนี้ `validate`, `idParamsSchema`, `prisma` และ `AppError` เป็น import ของไฟล์ที่วาง route สำหรับการแก้หรือลบให้ใช้เงื่อนไข owner ในคำสั่งที่เขียนลงฐานด้วย เช่น `updateMany({ where: { id, ownerId: req.user.id }, data: validatedPatch })` แล้วตรวจ `count` เมื่อสร้างรายการให้กำหนด `ownerId` จาก `req.user.id` [OWASP Authorization](https://cheatsheetseries.owasp.org/cheatsheets/Authorization_Cheat_Sheet.html)

| คำในโจทย์ | โมเดลการตัดสินสิทธิ์ | ตัวอย่าง |
| --- | --- | --- |
| เฉพาะ role ที่กำหนด | RBAC | `authorize('ADMIN', 'TEACHER')` ตามชื่อ role ที่ระบบใช้จริง |
| ต้องมี action ที่เจาะจง | Permission-based ตามนิยามในสไลด์ | ตรวจ `product:delete` จากสิทธิ์ที่ server โหลดให้ |
| พิจารณาคุณลักษณะหลายอย่าง | ABAC | ผู้ใช้ฝ่าย Finance เปิด Invoice ได้ในช่วงเวลาที่ policy กำหนด |
| ต้องเป็นเจ้าของ record | Object-level authorization | กรอง `ownerId` ด้วย ID ที่ Authentication ยืนยันแล้ว |

## Refresh and logout

ตัวอย่าง Register/Login ด้านบนออก access token อายุ 15 นาที ถ้าโจทย์เพิ่ม refresh ให้แยก endpoint `POST /api/auth/refresh` และเก็บสถานะ refresh session ในฐาน

| ตัว | ใช้ที่ไหน | อายุและการจัดเก็บ |
| --- | --- | --- |
| Access Token | ส่งแบบ Bearer ไป protected API | อายุสั้น เช่น 15 นาที ตัวอย่างนี้ใช้ signed JWT |
| Refresh Token | ส่งเฉพาะ endpoint ต่ออายุและ logout | อายุยาวกว่า ใช้ค่าสุ่มแบบ opaque และเก็บ hash ฝั่ง server |

ถ้าโจทย์ให้เก็บ refresh session ใน Prisma เพิ่ม `refreshSessions RefreshSession[]` ใน model `User` แล้วใช้โครงนี้

~~~prisma
model RefreshSession {
  id         BigInt    @id @default(autoincrement())
  userId     BigInt
  user       User      @relation(fields: [userId], references: [id], onDelete: Cascade)
  familyId   String    @db.Char(36)
  tokenHash  String    @unique @db.Char(64)
  expiresAt  DateTime
  usedAt     DateTime?
  revokedAt  DateTime?

  @@index([familyId])
  @@map("auth_refresh_sessions")
}
~~~

~~~js
import { createHash, randomBytes } from 'node:crypto'

const refreshToken = randomBytes(32).toString('base64url')
const tokenHash = createHash('sha256').update(refreshToken).digest('hex')
~~~

`SHA-256` ในตัวอย่างนี้ใช้กับ token ที่สร้างจากค่าสุ่ม 32 ไบต์ สำหรับ password ที่คนตั้งเองให้ใช้ Argon2id ตามขั้น Register

1. **ตอน Login** สร้าง refresh token แล้วเก็บ `tokenHash`, `userId`, `familyId`, `expiresAt`, `usedAt` และ `revokedAt` ให้ hash เป็น unique key ส่งค่าจริงให้ client เพียงครั้งที่ออก token
2. **ตอน Refresh** hash ค่าที่รับมา ค้น record และตรวจ `expiresAt`, `revokedAt`, `usedAt` และสถานะบัญชี เลือก session ทั้งชุดให้มีเวลาหมดอายุสูงสุดตามโจทย์
3. **หมุน token ใน transaction** ใช้ conditional update ที่ต้องตรง `id` พร้อม `usedAt: null`, `revokedAt: null` และ `expiresAt: { gt: now }` เช็กว่าอัปเดตได้หนึ่งแถว แล้วเก็บ hash ของ refresh token ใหม่ใน family เดิม ออก access token ใหม่หลัง transaction commit
4. **เมื่อพบการใช้ token ที่หมุนไปแล้ว** เพิกถอน refresh token ใน family เดียวกันและให้ล็อกอินใหม่ ให้ client ทำ refresh ทีละครั้งเพื่อลดการส่งคำขอซ้อนกัน
5. **ตอน Logout** เพิกถอน refresh session และล้าง token ฝั่ง client ถ้าต้องให้ access token ที่ออกไปแล้วหยุดใช้ทันที ให้ middleware ตรวจสถานะ session หรือ denylist ตาม `jti` ด้วย มิฉะนั้น access token เดิมใช้ได้จนถึง `exp`

ใช้ `randomUUID()` จาก `node:crypto` ตั้ง `familyId` เมื่อเริ่ม session ใหม่ และเก็บ `expiresAt` ของใบใหม่ให้ไม่เกินอายุสูงสุดที่กำหนดตอน Login ตอนหมุนให้ตรวจ `count === 1` ก่อนสร้าง replacement ใน transaction เดียวกัน ถ้าต้อง revoke family เมื่อเจอ reuse ให้ commit การ revoke ก่อนส่ง `401` เพื่อให้การเปลี่ยนแปลงถูกบันทึก

ถ้า client เป็นเบราว์เซอร์ ใช้ access token อายุสั้นใน memory และเก็บ refresh token ใน cookie `HttpOnly`, `Secure` พร้อม `SameSite` ตามรูปแบบเว็บของคุณ หาก browser แนบ cookie ให้อัตโนมัติ ให้ป้องกัน CSRF กับ refresh และ logout ด้วยวิธีที่เข้ากับระบบ เช่น CSRF token และการตรวจ origin สำหรับ server-side session แบบ cookie ให้หมุน session ID หลัง login และลบ session ฝั่ง server เมื่อ logout [OAuth 2.0 Security BCP](https://www.rfc-editor.org/rfc/rfc9700) · [OWASP Session Management](https://cheatsheetseries.owasp.org/cheatsheets/Session_Management_Cheat_Sheet.html)

## Keycloak

ใช้ส่วนนี้เมื่อโจทย์กำหนดว่า Auth Server ออก access token ให้ เช่น ตัวอย่างในสไลด์ INT161 หน้า 15–20 API อ่าน issuer, audience และ `jwks_uri` จากค่าของระบบที่ผู้สอนหรือผู้ดูแลระบุ แล้ว verify token ด้วย public key จาก JWKS

1. เปิด OIDC discovery ของ realm จาก path `/.well-known/openid-configuration` แล้วดู `issuer` กับ `jwks_uri`
2. ใช้ค่า `audience` ที่กำหนดให้ API และตรวจว่า issuer ออก access token โดยมี audience นี้ กำหนด algorithm ตาม realm เช่น `RS256`
3. อ่าน `sub` กับ role หลัง verify แล้ว โจทย์ Keycloak อาจใช้ `realm_access.roles` หรือ `resource_access[clientId].roles` ให้ใช้ตำแหน่งที่ mapper ของโจทย์กำหนด
4. ใน Express ให้ middleware แปลงผลเป็น `req.user` ก่อนเข้า authorization ถ้าข้อมูลผู้ใช้ผูกกับหลาย issuer ให้ใช้คู่ `iss + sub` เป็นตัวตนอ้างอิง

~~~js
import 'dotenv/config'
import { createRemoteJWKSet, jwtVerify } from 'jose'

const issuer = process.env.OIDC_ISSUER
const audience = process.env.OIDC_API_AUDIENCE
const jwksUri = process.env.OIDC_JWKS_URI

if (!issuer || !audience || !jwksUri) {
  throw new Error('Set OIDC_ISSUER, OIDC_API_AUDIENCE, and OIDC_JWKS_URI')
}

const publicKeys = createRemoteJWKSet(new URL(jwksUri))

export async function verifyKeycloakAccessToken(token) {
  const { payload } = await jwtVerify(token, publicKeys, {
    algorithms: ['RS256'],
    issuer,
    audience,
    requiredClaims: ['sub', 'iat', 'exp'],
  })
  if (typeof payload.sub !== 'string' || payload.sub.length === 0) {
    return null
  }

  const roles = payload.realm_access?.roles
  return {
    issuer: payload.iss,
    sub: payload.sub,
    roles: Array.isArray(roles) ? roles.filter(role => typeof role === 'string') : [],
  }
}
~~~

นำฟังก์ชันนี้ไปใช้หลังอ่าน Bearer header ใน `authenticate` ตรวจผล `null` ก่อนกำหนด `req.user` ตัวอย่างนี้คืน roles แบบ array ตอนตรวจสิทธิ์ใช้ `req.user.roles.includes('teacher')` หรือเช็กว่าตรงหนึ่งใน allowed roles ถ้า realm ออก token หลายชนิดให้ใช้ audience สำหรับ API และตรวจตัวระบุชนิด access token ตามสัญญาของ IdP ด้วย ให้ URL ของ JWKS มาจาก config ที่เชื่อถือได้ผ่าน HTTPS สำหรับระบบที่ใช้งานจริง กรณี token ไม่ผ่านให้ตอบ `401` ส่วน JWKS โหลดไม่ได้ให้จัดเป็นความขัดข้องของบริการ เช่น `503`

**ถ้าโจทย์ให้เลือกวิธีล็อกอินผ่าน IdP สำหรับเว็บใหม่** ใช้ Authorization Code + PKCE ตามประเภท client ใน OIDC ใช้ **ID token** เป็นข้อมูลยืนยันการเข้าสู่ระบบของ client และ **access token** สำหรับเรียก API ตัวอย่าง Direct Access ในสไลด์เป็น flow แบบ password grant ซึ่ง RFC 9700 กำหนดห้ามใช้ใน OAuth 2.0 [เอกสาร Keycloak OIDC](https://www.keycloak.org/securing-apps/oidc-layers) · [OAuth 2.0 Security BCP](https://www.rfc-editor.org/rfc/rfc9700#section-2.4)

## More patterns

| ถ้าโจทย์ขอเพิ่ม | เริ่มวางแผนแบบนี้ |
| --- | --- |
| ลืมรหัสผ่าน | Endpoint ขอ reset ตอบข้อความเดียวกันสำหรับทุก email ส่ง token สุ่มที่มีอายุสั้นไปยังช่องทางที่ผูกกับบัญชี เก็บ hash ของ token แบบใช้ครั้งเดียว ตอนตั้งรหัสใหม่ให้ consume token และเปลี่ยน password hash ใน transaction เดียวกัน พร้อมเพิกถอน session เก่า |
| MFA | หลังตรวจ password ให้ออกสถานะชั่วคราวสำหรับขั้นที่สอง ตรวจ TOTP หรือ WebAuthn ผ่านไลบรารีหรือ IdP ก่อนออก session หรือ access token สำหรับเรียก API |
| Session cookie | หลัง Login ใช้ session ID ใหม่แบบสุ่ม เก็บ session server-side และส่ง ID ผ่าน cookie แบบ `HttpOnly`, `Secure` และ `SameSite` ที่เหมาะสม วาง CSRF protection สำหรับคำขอที่แก้ข้อมูล |
| API key สำหรับ service | ออก key แบบสุ่มให้แต่ละ service เก็บ hash ผูกกับ scope และสถานะ ตรวจ scope ต่อ request และรองรับการปิดหรือหมุน key ทีละตัว |

[OWASP Forgot Password](https://cheatsheetseries.owasp.org/cheatsheets/Forgot_Password_Cheat_Sheet.html) · [OWASP MFA](https://cheatsheetseries.owasp.org/cheatsheets/Multifactor_Authentication_Cheat_Sheet.html) · [OWASP Session Management](https://cheatsheetseries.owasp.org/cheatsheets/Session_Management_Cheat_Sheet.html)

## Test in WebStorm

รัน `node .\src\app-for-6812346789.js` ในสำเนาฝึก เปิดไฟล์ใหม่ `auth-checks.http` แล้ววางตัวอย่างนี้ ใช้ email และรหัสผ่านจำลองสำหรับฐาน Auth กด Run ทีละ request จากบนลงล่าง [คู่มือ HTTP Client ของ WebStorm](https://www.jetbrains.com/help/webstorm/http-client-in-product-code-editor.html)

~~~http
@baseUrl = http://localhost:3000
@email = int161-student@example.test
@password = Int161-Local-Practice-8426

### Register a new USER
POST {{baseUrl}}/api/auth/register
Content-Type: application/json

{"email":"{{email}}","password":"{{password}}"}

> {%
  client.test("Create USER without exposing passwordHash", function () {
    client.assert(response.status === 201, "Expected 201 for a new email");
    client.assert(response.body.data.role === "USER", "Expected USER");
    client.assert(response.body.data.passwordHash === undefined, "Expected public fields only");
  });
%}

### Login and save the access token for subsequent requests
POST {{baseUrl}}/api/auth/login
Content-Type: application/json

{"email":"{{email}}","password":"{{password}}"}

> {%
  client.global.clear("accessToken");
  client.test("Login returns an access token", function () {
    client.assert(response.status === 200, "Expected login success");
    client.assert(typeof response.body.accessToken === "string", "Expected an access token");
  });
  if (response.status === 200 && typeof response.body?.accessToken === "string") {
    client.global.set("accessToken", response.body.accessToken);
  }
%}

### Missing credentials
GET {{baseUrl}}/api/auth/me

> {%
  client.test("Missing credentials return 401", function () {
    client.assert(response.status === 401, "Expected 401 without a token");
  });
%}

### Authenticated USER
GET {{baseUrl}}/api/auth/me
Authorization: Bearer {{accessToken}}

> {%
  client.test("Valid access token returns the current profile", function () {
    client.assert(response.status === 200, "Expected 200 for a valid token");
    client.assert(response.body.data.role === "USER", "Expected USER");
  });
%}

### Authenticated USER is denied an admin action
GET {{baseUrl}}/api/admin/ping
Authorization: Bearer {{accessToken}}

> {%
  client.test("USER cannot call the admin endpoint", function () {
    client.assert(response.status === 403, "Expected 403 for USER");
  });
%}
~~~

| เพิ่มการทดสอบกรณีนี้ | ผลที่คาด |
| --- | --- |
| สมัครด้วย email เดิม | `409` ตาม contract ของ lab |
| สมัครโดยเพิ่ม `role: "ADMIN"` ใน body | `400 VALIDATION_FAILED` |
| ล็อกอินด้วยรหัสผิดหรือ email ที่ยังไม่ลงทะเบียน | `401` พร้อมข้อความเดียวกัน |
| เรียก `/me` หลัง access token หมดอายุ | `401` แล้วต้อง Login ใหม่หรือใช้ Refresh ถ้าโจทย์มี endpoint นั้น |
| ผู้ใช้ `ADMIN` เรียก `/api/admin/ping` | `200` |
| ผู้ใช้ที่ valid พยายามอ่าน order ของคนอื่นในตัวอย่าง Ownership | `404` ตาม policy ของ route นั้น |
| ส่งเกินช่วงที่ credential limiter อนุญาต | `429` |

ถ้าต้องการบัญชี ADMIN สำหรับทดสอบ ให้สมัคร `int161-admin@example.test` อีกหนึ่งบัญชี จากนั้นกำหนด role ผ่าน SQL ในฐาน `int161_auth_lab`

~~~sql
UPDATE int161_auth_lab.auth_users
SET role = 'ADMIN'
WHERE email = 'int161-admin@example.test';
~~~

เปลี่ยน `@email` เป็น `int161-admin@example.test` รัน request Login เพื่ออัปเดต `accessToken` แล้วใช้ request นี้ตรวจว่าบัญชี ADMIN ได้ `200`

~~~http
### Authenticated ADMIN
GET {{baseUrl}}/api/admin/ping
Authorization: Bearer {{accessToken}}

> {%
  client.test("ADMIN can call the admin endpoint", function () {
    client.assert(response.status === 200, "Expected 200 for ADMIN");
  });
%}
~~~

## Troubleshooting

| อาการ | ตามไปดูที่ไหน |
| --- | --- |
| `400 VALIDATION_FAILED` ตอนส่ง login | เช็ก `Content-Type: application/json`, ชื่อ `email` และ `password` จากนั้นอ่าน `errors[*].field` |
| `401` ตอน Login | เช็กว่าใช้บัญชีจากฐานที่ `DB_*` ชี้อยู่ และสมัครก่อน Login ตัว lab ทำ lowercase ที่ email ก่อนค้น |
| `401` ตอนเรียก protected route | ดูว่ามี `Authorization: Bearer ...` แล้วเช็ก expiry, issuer, audience และ key จาก config ที่แอปใช้ |
| `403` ทั้งที่ Login ผ่าน | เช็ก role ของ user ในฐานและ role ที่ route ต้องการ ถ้าใช้ Keycloak ให้เทียบตำแหน่ง role claim และตัวพิมพ์ |
| `req.user` ว่าง | เช็กว่า `authenticate` ทำงานก่อน `authorize` และก่อน controller |
| `prisma.user` ใช้ไม่ได้ หรือไม่มีตาราง `auth_users` | ตรวจว่าเพิ่ม `model User` แล้ว รัน `db push` ในฐาน Auth และ `generate` จาก config เดียวกัน แล้ว restart Express |
| client เห็น HTML เมื่อเกิด error | ใส่ `app.use(errorHandler)` หลัง mount routes และเช็กว่า request เข้า app ตัวที่ถูก |
| `429` ตอนลองซ้ำหลายครั้ง | รอให้ครบ rate limit window ของ lab แล้วลองใหม่ เช็กว่าไม่ได้กด Run All ซ้ำหลายรอบ |
| JOSE หรือ Argon2 import ไม่ได้ | เช็กว่า `npm install` รันในสำเนาที่เปิดอยู่ และใช้ Node runtime ของโปรเจกต์นี้ |
| Keycloak verify ไม่ผ่าน | เทียบ issuer แบบเต็ม, audience สำหรับ API, algorithm ที่ IdP ใช้ และการเข้าถึง JWKS จากเครื่องที่รัน API |

### สูตรก่อนลงมือเมื่อได้โจทย์ใหม่

เขียนตารางสั้น ๆ ให้แต่ละ endpoint มี **input → คนที่ผ่าน → เงื่อนไขของ record → status ที่คาด** แล้วเริ่มทำ request สำเร็จกับ request ที่ต้องถูกปฏิเสธอย่างละหนึ่งกรณี เช่น `GET /api/orders/:id` ต้องมีตัวตนก่อน จากนั้นใช้ ID ที่ยืนยันแล้วเทียบ `ownerId` ใน Prisma ถ้า query ไม่มี record ที่มองเห็นได้จึงตอบตามสัญญาของโจทย์
