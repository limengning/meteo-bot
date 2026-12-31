import { rcp } from '@kit.RemoteCommunicationKit'

export const WEBSITE_ORIGIN = 'https://bot.6980.site'

interface WebsiteRequest {
  url: string
  body?: string
  accessToken?: string
  timeoutMs?: number
}

interface WebsiteReply {
  status: number
  body: string | null
  date?: string
}

export async function requestWebsite(value: string): Promise<string> {
  const input = JSON.parse(value) as WebsiteRequest
  if (!new RegExp(`^${WEBSITE_ORIGIN.replaceAll('.', '\\.')}/v1/(desktop/|computers(?:[/?]|$)|mobile/)`).test(input.url)) {
    throw new Error('Unexpected website request')
  }
  const headers: rcp.RequestHeaders = {}
  if (input.accessToken) {
    headers['Authorization'] = `Bearer ${input.accessToken}`
  }
  if (input.body !== undefined) {
    headers['Content-Type'] = 'application/json'
  }
  const timeout = Math.min(input.timeoutMs ?? 15_000, 25_000)
  const request = new rcp.Request(input.url, input.body === undefined ? 'GET' : 'POST', headers, input.body)
  const session = rcp.createSession({ requestConfiguration: { transfer: {
    autoRedirect: false,
    timeout: { connectMs: timeout, transferMs: timeout }
  } } })
  try {
    const response = await session.fetch(request)
    const reply: WebsiteReply = {
      status: response.statusCode,
      body: response.toString(),
      date: response.headers['date']?.[0]
    }
    return JSON.stringify(reply)
  } finally {
    session.close()
  }
}
