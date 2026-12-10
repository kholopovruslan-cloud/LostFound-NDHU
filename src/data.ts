export const locations = [
  { name: 'Library', lat: 23.89683, lng: 121.5422, category: 'Academic' },
  { name: 'Student Activities Center', lat: 23.89805, lng: 121.5429, category: 'Student life' },
  { name: 'Administration Building', lat: 23.89165, lng: 121.54485, category: 'Administration' },
  { name: 'Science and Engineering Building I', lat: 23.89772, lng: 121.54435, category: 'Academic' },
  { name: 'Science and Engineering Building II', lat: 23.89722, lng: 121.54528, category: 'Academic' },
  { name: 'Dormitory I', lat: 23.89582, lng: 121.53744, category: 'Dormitory' },
  { name: 'Dormitory II', lat: 23.89495, lng: 121.53692, category: 'Dormitory' },
  { name: 'Dormitory III', lat: 23.89415, lng: 121.53645, category: 'Dormitory' },
  { name: 'Dormitory IV', lat: 23.89335, lng: 121.5361, category: 'Dormitory' },
  { name: 'Dormitory V', lat: 23.90025, lng: 121.54755, category: 'Dormitory' },
  { name: 'Dormitory VI', lat: 23.90242, lng: 121.5482, category: 'Dormitory' },
  { name: 'Dormitory VII', lat: 23.89903, lng: 121.54905, category: 'Dormitory' },
  // Approximate residential-area point from the official campus plan; report pins remain user-adjustable.
  { name: 'Dormitory VIII', lat: 23.90072, lng: 121.54863, category: 'Dormitory' },
  { name: 'Indoor Sports Center', lat: 23.90308, lng: 121.5447, category: 'Sports' },
  { name: 'Athletic Field', lat: 23.90402, lng: 121.54235, category: 'Sports' },
  { name: 'Swimming Pools', lat: 23.90212, lng: 121.54135, category: 'Sports' },
  { name: 'Lakeside Restaurant', lat: 23.89572, lng: 121.54085, category: 'Dining' },
  { name: 'Campus Security Office', lat: 23.8909, lng: 121.54525, category: 'Recovery point' },
  { name: 'Main Entrance', lat: 23.89025, lng: 121.54562, category: 'Entrance' },
  { name: 'North Entrance', lat: 23.90515, lng: 121.54315, category: 'Entrance' },
  { name: 'Hwa Lake', lat: 23.89715, lng: 121.53895, category: 'Landmark' },
  { name: 'Dong Lake', lat: 23.8924, lng: 121.5415, category: 'Landmark' },
  { name: 'Other campus location', lat: 23.89683, lng: 121.5422, category: 'Other' },
] as const

export type ItemStatus = 'lost' | 'found'
export type Item = {
  id: string
  user_id: string | null
  status: ItemStatus
  title: string
  category: string
  description: string
  private_detail?: string
  location_name: string
  latitude: number
  longitude: number
  photo_urls: string[]
  created_at: string
  is_resolved: boolean
  updated_at?: string
  archived_at?: string | null
  is_stale?: boolean
  is_archived?: boolean
  can_verify_claims?: boolean
  demo?: boolean
  demo_owner?: boolean
}

export type RecoveryPoint = {
  id: string
  name: string
  description: string
  latitude: number
  longitude: number
  is_active: boolean
}

export const initialRecoveryPoints: RecoveryPoint[] = [
  { id: 'demo-security', name: 'Campus Security Office', description: 'Main entrance area · confirm staffed hours with campus security.', latitude: 23.8909, longitude: 121.54525, is_active: true },
  { id: 'demo-sac', name: 'Student Activities Center', description: 'Central campus · agree on a public handover time.', latitude: 23.89805, longitude: 121.5429, is_active: true },
]

export const categories = ['Electronics', 'Personal items', 'Keys & access cards', 'Clothing', 'Books & stationery', 'Other']
export const campusZones = [
  { name: 'Academic zone', categories: ['Academic'] },
  { name: 'Administrative zone', categories: ['Administration'] },
  { name: 'Residential zone', categories: ['Dormitory'] },
  { name: 'Campus amenities', categories: ['Student life', 'Sports', 'Dining', 'Recovery point', 'Entrance', 'Landmark'] },
  { name: 'Other', categories: ['Other'] },
] as const
export function locationForItem(item: Pick<Item, 'location_name'>) {
  return locations.find((location) => location.name === item.location_name)
}
export function zoneForItem(item: Pick<Item, 'location_name'>) {
  const category = locationForItem(item)?.category || 'Other'
  return campusZones.find((zone) => (zone.categories as readonly string[]).includes(category))?.name || 'Other'
}
export function dormitoryNames() {
  return locations.filter((location) => location.category === 'Dormitory').map((location) => location.name)
}
const demoPhoto = (file: string) => `${import.meta.env.BASE_URL}demo-items/${file}`

export const initialItems: Item[] = [
  { id: 'demo-1', user_id: null, status: 'lost', title: 'Navy blue backpack', category: 'Personal items', description: 'Lost near the library entrance.', location_name: 'Library', latitude: 23.89683, longitude: 121.5422, photo_urls: [demoPhoto('backpack.jpg')], created_at: new Date(Date.now() - 25 * 60000).toISOString(), is_resolved: false, demo: true },
  { id: 'demo-2', user_id: null, status: 'found', title: 'Stainless steel bottle', category: 'Personal items', description: 'Found on a table in the student center.', location_name: 'Student Activities Center', latitude: 23.89805, longitude: 121.5429, photo_urls: [demoPhoto('bottle.jpg')], created_at: new Date(Date.now() - 95 * 60000).toISOString(), is_resolved: false, demo: true },
  { id: 'demo-3', user_id: null, status: 'lost', title: 'Dormitory access card', category: 'Keys & access cards', description: 'Blue access card with a small sticker.', location_name: 'Dormitory III', latitude: 23.89415, longitude: 121.53645, photo_urls: [demoPhoto('access-card.jpg')], created_at: new Date(Date.now() - 4 * 3600000).toISOString(), is_resolved: false, demo: true },
  { id: 'demo-4', user_id: null, status: 'found', title: 'Keys with green keychain', category: 'Keys & access cards', description: 'A few keys on a green tag.', location_name: 'Indoor Sports Center', latitude: 23.90308, longitude: 121.5447, photo_urls: [demoPhoto('keys.jpg')], created_at: new Date(Date.now() - 8 * 3600000).toISOString(), is_resolved: false, demo: true },
  { id: 'demo-5', user_id: null, status: 'lost', title: 'Black wireless earbuds', category: 'Electronics', description: 'Small charging case, matte black.', location_name: 'Science and Engineering Building I', latitude: 23.89772, longitude: 121.54435, photo_urls: [demoPhoto('earbuds.jpg')], created_at: new Date(Date.now() - 22 * 3600000).toISOString(), is_resolved: false, demo: true },
  { id: 'demo-6', user_id: null, status: 'found', title: 'Transparent umbrella', category: 'Personal items', description: 'Left beside the library front desk.', location_name: 'Library', latitude: 23.89683, longitude: 121.5422, photo_urls: [demoPhoto('umbrella.jpg')], created_at: new Date(Date.now() - 30 * 3600000).toISOString(), is_resolved: false, demo: true },
]

export function itemGlyph(item: Pick<Item, 'title' | 'category'>) {
  const text = (item.title + ' ' + item.category).toLowerCase()
  if (text.includes('backpack') || text.includes('bag')) return 'backpack'
  if (text.includes('bottle')) return 'bottle'
  if (text.includes('card') || text.includes('key')) return 'key'
  if (text.includes('earbud') || text.includes('electronic')) return 'headphones'
  if (text.includes('umbrella')) return 'umbrella'
  if (text.includes('book')) return 'book'
  return 'package'
}

export function publicCoordinates(item: Item): [number, number] {
  // Roughly 100 m precision keeps exact handover spots private while preserving a useful campus area.
  return [Number(item.latitude.toFixed(3)), Number(item.longitude.toFixed(3))]
}

export function relativeDate(date: string, language: 'en' | 'zh-TW' = 'en') {
  const minutes = Math.max(1, Math.floor((Date.now() - new Date(date).getTime()) / 60000))
  if (minutes < 60) return language === 'zh-TW' ? `${minutes} 分鐘前` : `${minutes} min ago`
  const hours = Math.floor(minutes / 60)
  if (hours < 24) return language === 'zh-TW' ? `${hours} 小時前` : `${hours} hr${hours === 1 ? '' : 's'} ago`
  const days = Math.floor(hours / 24)
  return language === 'zh-TW' ? `${days} 天前` : `${days} day${days === 1 ? '' : 's'} ago`
}

export function matchingItems(items: Item[], item: Item) {
  const words = new Set(item.title.toLowerCase().split(/\W+/).filter((word) => word.length > 2))
  return items.filter((candidate) => {
    if (candidate.id === item.id || candidate.status === item.status || candidate.is_resolved || item.is_resolved) return false
    const overlap = candidate.category === item.category || candidate.title.toLowerCase().split(/\W+/).some((word) => words.has(word))
    if (!overlap) return false
    const hours = Math.abs(new Date(item.created_at).getTime() - new Date(candidate.created_at).getTime()) / 3600000
    return hours < 24 * 30
  }).map((candidate) => {
    const sharedWords = candidate.title.toLowerCase().split(/\W+/).filter((word) => words.has(word)).length
    const distance = Math.hypot((item.latitude - candidate.latitude) * 85, (item.longitude - candidate.longitude) * 102)
    const score = Math.min(98, 58 + (candidate.category === item.category ? 20 : 0) + Math.min(12, sharedWords * 6) + (distance < 0.5 ? 8 : distance < 2 ? 4 : 0))
    return { item: candidate, score }
  }).sort((a, b) => b.score - a.score).slice(0, 3)
}


