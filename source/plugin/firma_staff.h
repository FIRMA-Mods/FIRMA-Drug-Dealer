/* Firma employees have no connection to street slots or drug_crew_looks.txt.
 * The serial belongs to the employment contract, not to the temporary slot. */
#define FIRMA_N 9
typedef struct {
    __declspec(align(16)) Slot ped;
    unsigned id, seen, reported;
    int guard, mode, uniform, applied;
    unsigned ordered_entity;
} FirmaPost;
enum { FIRMA_JOB, FIRMA_FOLLOW, FIRMA_DEFEND, FIRMA_STAY };
static FirmaPost firma_posts[FIRMA_N];
/* An outfit is only safe on the model which provided it. Keep personal
 * appearances untouched while the shared wardrobe is enabled. */
static unsigned firma_look_key(const FirmaPost *p) {
    return p->uniform ? 0xffffffffu : p->id;
}
static int firma_index(const Slot *s) {
    int i;
    for (i=0;i<FIRMA_N;i++) if (&firma_posts[i].ped==s) return i;
    return -1;
}
typedef struct { unsigned id, outfit; uint64_t model; } FirmaLook;
static FirmaLook firma_looks[128];
static unsigned firma_count;
static bool firma_loaded, firma_dirty;
static wchar_t firma_path[MAX_PATH*2];
static unsigned firma_outfit(unsigned id, uint64_t model) {
    unsigned i;
    for (i=0;i<firma_count;i++) {
        FirmaLook *v=&firma_looks[i];
        if (v->id==id && v->model==model) return v->outfit;
    }
    return 0;
}
static void firma_remember(unsigned id, uint64_t model, unsigned outfit) {
    FirmaLook *v;
    if (!outfit || !id || !model || firma_outfit(id,model)) return;
    if (firma_count==128) {
        memmove(firma_looks,firma_looks+1,127*sizeof(FirmaLook));
        --firma_count;
    }
    v=&firma_looks[firma_count++];
    v->id=id; v->model=model; v->outfit=outfit;
    firma_dirty=true;
}
static void firma_load(void) {
    char buf[8192], *line, *next=NULL;
    if (firma_loaded) return;
    firma_loaded=true;
    if (!data_path(firma_path,L"firma_staff_looks.txt")) { firma_path[0]=0; return; }
    if (!file_get(firma_path,buf,sizeof buf)) return;
    for (line=strtok_s(buf,"\r\n",&next);line;line=strtok_s(NULL,"\r\n",&next)) {
        unsigned id,outfit;
        unsigned long long model;
        if (sscanf_s(line,"%u %16llx %8x",&id,&model,&outfit)==3) firma_remember(id,model,outfit);
    }
    firma_dirty=false;
}
static void firma_save(void) {
    unsigned i;
    char buf[8192];
    int n=0;
    if (!firma_dirty || !firma_path[0]) return;
    for (i=0;i<firma_count;i++) {
        FirmaLook *v=&firma_looks[i];
        int len=_snprintf_s(buf+n,sizeof buf-n,_TRUNCATE,"%u %016llx %08x\r\n",v->id,(unsigned long long)v->model,v->outfit);
        if (len<=0) return;
        n+=len;
    }
    file_put(firma_path,buf);
    firma_dirty=false;
}
static void firma_tick(void);
