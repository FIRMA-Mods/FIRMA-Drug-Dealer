/* CUST @ slot id [x y z heading model idle guard [order uniform]]. Zero id releases one post. */
static void firma_clear(FirmaPost *p) {
    bool blocked=p->ped.blocked;
    if (!p->id) return;
    slot_delete(&p->ped);
    memset(p,0,sizeof *p);
    p->ped.blocked=blocked;
}
static void firma_command(const char *line) {
    int slot,act,guard,got,mode=0,uniform=0;
    unsigned id;
    float x,y,z,heading;
    char hex[20];
    unsigned long long model;
    FirmaPost *p;
    Slot *s;
    got=sscanf_s(line,"%d %u %f %f %f %f %16s %d %d %d %d",&slot,&id,&x,&y,&z,&heading,hex,(unsigned)sizeof hex,&act,&guard,&mode,&uniform);
    if (got<2 || slot<1 || slot>FIRMA_N) return;
    p=&firma_posts[slot-1];
    if (!id) { if (got==2) firma_clear(p); return; }
    if ((got!=9 && got!=11) || id==0xffffffffu || mode<0 || mode>FIRMA_STAY ||
        uniform<0 || uniform>1 || strlen(hex)!=16 || strspn(hex,"0123456789abcdefABCDEF")!=16 ||
        !(x>-100000 && x<100000 && y>-100000 && y<100000 && z>-2000 && z<5000 &&
          heading>=0 && heading<=360 && act>=1 && act<=3 && guard>=0 && guard<=1)) return;
    model=_strtoui64(hex,NULL,16);
    if (!model || g_cust.blocked || cust_off()) return;
    firma_load();
    s=&p->ped;
    if (p->id && (id!=p->id || model!=s->model || guard!=p->guard ||
        uniform!=p->uniform || (p->mode!=FIRMA_JOB && mode==FIRMA_JOB) ||
        (s->pos[0]-x)*(s->pos[0]-x)+(s->pos[1]-y)*(s->pos[1]-y)+(s->pos[2]-z)*(s->pos[2]-z)>1.0f)) firma_clear(p);
    if (!p->id) {
        s->who=guard?"Firma security":"Firma staff";
        s->customer=true;
        p->id=id; p->guard=guard;
        logf_("Firma: employee %u, place %d, model %016llx",id,slot,model);
    }
    if (p->mode!=mode || p->uniform!=uniform)
        logf_("Firma: employee %u order=%d uniform=%d",id,mode,uniform);
    p->mode=mode;
    p->uniform=uniform;
    p->seen=g_tick;
    s->act=act;
    slot_spawn(s,x,y,z,heading,model);
}
static void firma_tick(void) {
    int i;
    for (i=0;i<FIRMA_N && g_state==1;i++) {
        FirmaPost *p=&firma_posts[i];
        Slot *s=&p->ped;
        if (!p->id) continue;
        if ((unsigned)(g_tick-p->seen)>1800) { firma_clear(p); continue; }
        slot_step(s);
        if (g_tick%43!=(unsigned)i && (p->mode==FIRMA_JOB || (p->applied==p->mode && p->ordered_entity==s->ent_id))) continue;
        if (s->blocked || !slot_alive(s) || ped_dead(s)) { p->reported=0; continue; }
        if (p->reported!=s->ent_id) {
            __declspec(align(16)) float pos[4]={0};
            if (ped_native(s,RVA_NAT_ENTITY_COORDS,0,0,pos)) {
                logf_("Firma: employee %u active at %.2f %.2f %.2f",p->id,pos[0],pos[1],pos[2]);
                p->reported=s->ent_id;
            }
        }
        if (p->mode==FIRMA_JOB) {
            p->ordered_entity=s->ent_id;
            if (s->act && x_on(X_ANIM)) crew_idle(s);
        } else firma_order(p,i);
    }
    if (firma_dirty) firma_save();
}
