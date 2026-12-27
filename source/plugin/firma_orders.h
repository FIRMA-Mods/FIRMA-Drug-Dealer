/* Property employees never join the persistent player group. A fresh task
 * replaces the previous order, without letting ambient retaliation run. */
static void firma_order(FirmaPost *p,int i) {
    __declspec(align(16)) uint64_t you[2]={0},side[4]={0};
    Slot *s=&p->ped;
    bool reset;
    if (!x_on(X_BODY) || !you_handle(you) || !you[0]) return;
    reset=p->ordered_entity!=s->ent_id || p->applied!=p->mode ||
        s->body_leader[0]!=you[0] || s->body_leader[1]!=you[1] ||
        (x_on(X_FOE) && fights_you(s->handle,you));
    if (reset) {
        if (!ped_native(s,RVA_NAT_BLOCK_EVENTS,1,0,NULL) ||
            !ped_native(s,RVA_NAT_CLEAR_TASKS,0,0,NULL)) return;
        s->body_fight=false;
        s->body_set=true;
        s->body_leader[0]=you[0];
        s->body_leader[1]=you[1];
        s->sided=handle_native(you,RVA_NAT_REL_GROUP_OF,0,0,side) && (uint32_t)side[0] &&
            ped_native(s,RVA_NAT_REL_GROUP,(uint32_t)side[0],0,NULL);
        if (p->mode!=FIRMA_FOLLOW) {
            ped_native(s,RVA_NAT_STAND_STILL,(uint32_t)-1,0,NULL);
            ped_native(s,RVA_NAT_KEEP_TASK,1,0,NULL);
        }
        p->applied=p->mode;
        p->ordered_entity=s->ent_id;
        logf_("Firma: order %d applied to employee %u",p->mode,p->id);
    }
    if (p->mode==FIRMA_FOLLOW) {
        if (reset || ++s->body_follow>=5) body_follow(s,i,you);
    } else if (p->mode==FIRMA_DEFEND) {
        Slot *list[MAX_FOES+3+MAX_DLG+MAX_RIVAL], *best=NULL;
        float limit=30.0f*30.0f;
        int n=body_threats(list),j;
        if (g_att_left>0 && x_on(X_REACT) && x_on(X_FOE) && g_att.handle[0] &&
            !g_att.blocked && fights_you(g_att.handle,you)) list[n++]=&g_att;
        for (j=0;j<n;j++) {
            Slot *f=list[j];
            __declspec(align(16)) float pos[4]={0};
            float dx,dy,dz,d2;
            if (!f || f->blocked || !f->handle[0] || is_yours(f->handle) ||
                (f->handle[0]==you[0] && f->handle[1]==you[1]) || !car_coords(f->handle,pos)) continue;
            dx=pos[0]-s->pos[0];dy=pos[1]-s->pos[1];dz=pos[2]-s->pos[2];
            d2=dx*dx+dy*dy+dz*dz;
            if (d2<limit) { limit=d2;best=f; }
        }
        if (best) ally_fight(s,0,you,&best,1);
        else ally_rest(s,true,i,you);
    }
}
