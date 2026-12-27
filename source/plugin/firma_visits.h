/* Seventh buyer reserved for Firma. Never touches money or stock. */
static unsigned firma_contact;
static Slot *firma_recipient(int slot) {
    FirmaPost *p;
    if (slot<1 || slot>FIRMA_N || !firma_contact) return NULL;
    p=&firma_posts[slot-1];
    if (p->id!=firma_contact || p->mode!=FIRMA_JOB || p->ped.blocked ||
        !slot_alive(&p->ped) || ped_dead(&p->ped) || p->ped.body_fight) return NULL;
    return &p->ped;
}
static void firma_visit_cmd(const char *line) {
    int kind,slot;
    unsigned id;
    float x,y,z,h;
    char hex[20];
    uint64_t model;
    Slot *s=g_buy[FIRMA_VISIT];
    int n=sscanf_s(line,"%d %d %u %f %f %f %f %16s",&kind,&slot,&id,&x,&y,&z,&h,hex,(unsigned)sizeof hex);
    if (n==1 && kind==0) {
        if (g_bs[FIRMA_VISIT].state!=B_FREE) buy_go(FIRMA_VISIT,"property unloaded");
        firma_contact=0;
        return;
    }
    if (n!=8 || (kind!=1 && kind!=2) || slot<1 || slot>FIRMA_N || !id ||
        !(x>-100000 && x<100000 && y>-100000 && y<100000 && z>-2000 && z<5000 && h>=0 && h<360) ||
        strlen(hex)!=16 || strspn(hex,"0123456789abcdefABCDEF")!=16 ||
        g_bs[FIRMA_VISIT].state!=B_FREE || s->ent || s->wait || s->blocked || g_state!=1 ||
        g_cust.blocked || cust_off() || !x_on(X_RIVAL) || !x_on(X_WALK) || !x_on(X_ANIM) ||
        g_rival_hot || g_scuffle) return;
    model=_strtoui64(hex,NULL,16);
    if (!model) return;
    firma_contact=id;
    if (!firma_recipient(slot)) { firma_contact=0;return; }
    s->who=kind==2?"Firma supplier":"Firma customer";
    g_bs[FIRMA_VISIT].state=B_COME;
    g_bs[FIRMA_VISIT].place=slot;
    g_bs[FIRMA_VISIT].kind=kind==2?'u':'f';
    g_bs[FIRMA_VISIT].since=GetTickCount64();
    g_bs[FIRMA_VISIT].close=0;
    slot_spawn(s,x,y,z,h,model);
    logf_("%s: visiting employee %u at slot %d",s->who,id,slot);
}
