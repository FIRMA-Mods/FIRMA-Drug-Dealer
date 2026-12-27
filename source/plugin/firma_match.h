/* One synchronous per-thread response. A match consumes one read.
 * H queries also return the 16-byte ped handle, least significant bit first.
 * Never invoke gameplay natives from the event callback. */
static __declspec(thread) int firma_match;
static __declspec(thread) uint64_t firma_reply[2];
static SHORT firma_read(void) {
    if (firma_match==-1) { firma_match=0; return (SHORT)0x8000; }
    if (firma_match<=0) return 0;
    int bit=129-firma_match--;
    if (bit==0) return (SHORT)0x8000;
    --bit;
    return ((firma_reply[bit/64]>>(bit%64))&1) ? (SHORT)0x8000 : 0;
}
static void firma_match_event(void *user,const Str *name,const Str *payload) {
    char text[56];
    int slot;
    unsigned id;
    unsigned long long lo,hi;
    (void)user;(void)name;
    firma_match=0;
    if (!payload || !payload->ptr || payload->len>=sizeof(text)) return;
    memcpy(text,payload->ptr,payload->len);
    text[payload->len]=0;
    if (sscanf_s(text,"\"H:%d:%u\"",&slot,&id)==2) {
        if (slot<1 || slot>FIRMA_N || !id || g_state!=1) return;
        const FirmaPost *p=&firma_posts[slot-1];
        if (p->id!=id || !p->reported || p->reported!=p->ped.ent_id || p->ped.blocked ||
            !slot_alive(&p->ped)) return;
        firma_reply[0]=p->ped.handle[0];
        firma_reply[1]=p->ped.handle[1];
        firma_match=129;
        return;
    }
    if (sscanf_s(text,"\"%d:%u:%16llx:%16llx\"",&slot,&id,&lo,&hi)!=4 ||
        slot<1 || slot>FIRMA_N || !id || !lo || g_state!=1) return;
    const FirmaPost *p=&firma_posts[slot-1];
    if (p->id==id && p->ped.handle[0]==lo && p->ped.handle[1]==hi && p->ped.ent_id)
        firma_match=-1;
}
