'use strict'

const http = require('node:http')
const fs = require('node:fs/promises')
const path = require('node:path')
const subjects = require('../data/subjects.js')

const root = path.resolve(__dirname, '..')
const port = Number(process.env.PORT) || 3000
const dbeExamsUrl = 'https://www.education.gov.za/Curriculum/NationalSeniorCertificate(NSC)Examinations/tabid/338/Default.aspx'
const mimeTypes = {
  '.css': 'text/css; charset=utf-8',
  '.html': 'text/html; charset=utf-8',
  '.ico': 'image/x-icon',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.js': 'text/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.png': 'image/png',
  '.svg': 'image/svg+xml',
  '.webmanifest': 'application/manifest+json',
  '.webp': 'image/webp'
}

function sendJson(response, status, data) {
  response.writeHead(status, {
    'Cache-Control': 'no-store',
    'Content-Type': 'application/json; charset=utf-8',
    'X-Content-Type-Options': 'nosniff'
  })
  response.end(JSON.stringify(data))
}

function metadataFor(relativeFile) {
  const name = path.basename(relativeFile)
  const normalized = name.toLowerCase()
  const subject = subjects.find(item =>
    item.id === 'mathematical-literacy'
      ? /mathematics\s*literacy|maths\s*lit/.test(normalized)
      : item.id === 'mathematics'
        ? /mathematics|maths/.test(normalized)
        : item.keywords.some(keyword => normalized.includes(keyword.toLowerCase()))
  )
  const grade = normalized.match(/grade\s*(10|11|12)/)?.[1] || ''
  const year = normalized.match(/(?<!\d)(20\d{2})(?!\d)/)?.[1] || ''
  const paper = normalized.match(/(?:paper\s*|\bp)([1-2])\b/)?.[1] || ''
  const language = /english.*afrikaans|afrikaans.*english|eng\s*&\s*afr|afr\s*&\s*eng/.test(normalized)
    ? 'Bilingual'
    : /afrikaans|\bafr\b/.test(normalized)
      ? 'Afrikaans'
      : /english|\beng\b/.test(normalized)
        ? 'English'
        : 'Not specified'
  const type = /possible answers|memo|marking guideline|marking memorandum/.test(normalized)
    ? 'Marking guideline'
    : /answer\s*book/.test(normalized)
      ? 'Answer book'
      : /addendum/.test(normalized)
        ? 'Addendum'
        : /errata/.test(normalized)
          ? 'Errata'
          : 'Question paper'

  return {
    file: relativeFile.split(path.sep).join('/'),
    name: path.basename(name, path.extname(name)),
    grade,
    year,
    subject: subject?.id || 'other',
    subjectName: subject?.name || 'Other',
    paper: paper ? `Paper ${paper}` : '',
    language,
    type
  }
}

async function collectPapers(directory = root, files = []) {
  const entries = await fs.readdir(directory, { withFileTypes: true })
  for (const entry of entries) {
    if (entry.name.startsWith('.') || entry.name === 'node_modules') continue
    const fullPath = path.join(directory, entry.name)
    if (entry.isDirectory()) {
      if (path.relative(root, fullPath).split(path.sep)[0] === 'api') continue
      await collectPapers(fullPath, files)
    } else if (entry.isFile() && path.extname(entry.name).toLowerCase() === '.pdf') {
      files.push(metadataFor(path.relative(root, fullPath)))
    }
  }
  return files
}

async function handleApi(request, response, url) {
  if (request.method !== 'GET') {
    sendJson(response, 405, { error: 'Method not allowed' })
    return
  }

  if (url.pathname === '/api/health') {
    sendJson(response, 200, { ok: true, service: 'sa-exam-tracker', source: 'local filesystem' })
    return
  }

  if (url.pathname === '/api/subjects') {
    sendJson(response, 200, { subjects, source: 'CAPS subject catalogue' })
    return
  }

  if (url.pathname === '/api/papers') {
    const grade = url.searchParams.get('grade') || ''
    const subject = url.searchParams.get('subject') || ''
    let papers = await collectPapers()
    if (grade) papers = papers.filter(paper => paper.grade === grade)
    if (subject) papers = papers.filter(paper => paper.subject === subject)
    papers.sort((a, b) => b.year.localeCompare(a.year) || a.name.localeCompare(b.name))
    sendJson(response, 200, {
      papers,
      count: papers.length,
      source: papers.length ? 'local' : 'Department of Basic Education',
      fallbackUrl: papers.length ? null : dbeExamsUrl
    })
    return
  }

  sendJson(response, 404, { error: 'API route not found' })
}

async function handleRequest(request, response) {
  const url = new URL(request.url, `http://${request.headers.host || 'localhost'}`)
  if (url.pathname.startsWith('/api/')) {
    await handleApi(request, response, url)
    return
  }

  if (request.method !== 'GET' && request.method !== 'HEAD') {
    response.writeHead(405, { Allow: 'GET, HEAD' })
    response.end('Method not allowed')
    return
  }

  let decodedPath
  try {
    decodedPath = decodeURIComponent(url.pathname)
  } catch {
    response.writeHead(400)
    response.end('Bad request')
    return
  }

  const relativePath = decodedPath === '/' ? 'home.html' : decodedPath.replace(/^\/+/, '')
  const filePath = path.resolve(root, relativePath)
  if (filePath !== root && !filePath.startsWith(`${root}${path.sep}`)) {
    response.writeHead(403)
    response.end('Forbidden')
    return
  }
  if (filePath.startsWith(path.join(root, 'api') + path.sep)) {
    response.writeHead(404)
    response.end('Not found')
    return
  }

  try {
    const file = await fs.readFile(filePath)
    response.writeHead(200, {
      'Cache-Control': 'no-cache',
      'Content-Length': file.length,
      'Content-Type': mimeTypes[path.extname(filePath).toLowerCase()] || 'application/octet-stream',
      'X-Content-Type-Options': 'nosniff'
    })
    response.end(request.method === 'HEAD' ? undefined : file)
  } catch {
    response.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8' })
    response.end('Not found')
  }
}

if (require.main === module) {
  const server = http.createServer((request, response) => {
    handleRequest(request, response).catch(error => {
      console.error(error)
      if (!response.headersSent) sendJson(response, 500, { error: 'Internal server error' })
      else response.destroy(error)
    })
  })
  server.listen(port, () => console.log(`SA Exam Tracker listening on http://localhost:${port}`))
}

module.exports = { collectPapers, handleRequest, metadataFor }
