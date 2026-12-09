export const ROCKET_VIDEO_PATH = '/assets/rocket/orbit-loop-720p60.mp4'
export const ROCKET_VIDEO_BYTES = 18_813_173

// Static Assets serves the full object. Read only until the requested range is complete.
function sliceBody(body, start, length) {
  const reader = body.getReader()
  let remaining = length
  return new ReadableStream({
    async pull(controller) {
      while (remaining > 0) {
        const { value, done } = await reader.read()
        if (done) throw new Error('Incomplete Rocket video asset')
        if (start >= value.length) {
          start -= value.length
          continue
        }
        const chunk = value.subarray(start, start + remaining)
        start = 0
        remaining -= chunk.length
        controller.enqueue(chunk)
        if (remaining === 0) {
          controller.close()
          void reader.cancel().catch(() => {})
        }
        return
      }
    },
    cancel(reason) { return reader.cancel(reason) },
  })
}

export async function rocketVideo(request, assets) {
  if (request.method !== 'GET' && request.method !== 'HEAD') {
    return new Response(null, { status: 405, headers: { Allow: 'GET, HEAD' } })
  }
  const headers = new Headers(request.headers)
  headers.delete('Range')
  headers.delete('If-Range')
  headers.set('Accept-Encoding', 'identity')
  const asset = await assets.fetch(new Request(request, { headers }))
  if (asset.status !== 200 || !asset.headers.get('Content-Type')?.startsWith('video/mp4')) return asset

  const responseHeaders = new Headers(asset.headers)
  responseHeaders.set('Accept-Ranges', 'bytes')
  const match = /^bytes=(\d*)-(\d*)$/i.exec(request.headers.get('Range') ?? '')
  const validator = request.headers.get('If-Range')
  // The asset binding can omit Content-Length even when the edge adds it later.
  const size = Number(responseHeaders.get('Content-Length')) || ROCKET_VIDEO_BYTES
  if (!asset.body || !match || (!match[1] && !match[2])
      || (validator && validator !== responseHeaders.get('ETag') && validator !== responseHeaders.get('Last-Modified'))) {
    return new Response(asset.body, { status: 200, headers: responseHeaders })
  }

  const start = match[1] ? Number(match[1]) : Math.max(0, size - Number(match[2]))
  const end = match[1] && match[2] ? Math.min(size - 1, Number(match[2])) : size - 1
  if (start > end || start >= size) {
    void asset.body.cancel().catch(() => {})
    return new Response(null, { status: 416, headers: { 'Accept-Ranges': 'bytes', 'Content-Range': `bytes */${size}` } })
  }

  const length = end - start + 1
  responseHeaders.set('Content-Range', `bytes ${start}-${end}/${size}`)
  responseHeaders.set('Content-Length', String(length))
  const stream = new FixedLengthStream(length)
  void sliceBody(asset.body, start, length).pipeTo(stream.writable).catch(() => {})
  return new Response(stream.readable, { status: 206, headers: responseHeaders })
}
