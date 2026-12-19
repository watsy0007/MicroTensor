#include "bpe.h"
#define PCRE2_CODE_UNIT_WIDTH 8
#include <pcre2.h>
#include <unicode/unistr.h>
#include <unicode/normalizer2.h>
#include <unicode/utf8.h>
#include <unordered_map>
#include <vector>
#include <string>
#include <memory>
#include <stdexcept>
#include <cstdio>
#include <limits>
using S=std::string;
using I=int64_t;
static void require(bool b) { if(!b) throw std::runtime_error("invalid BPE data"); }
static uint64_t le(const uint8_t *p,int n) { uint64_t v=0; for(int i=0;i<n;i++) v|=uint64_t(p[i])<<(8*i); return v; }
static std::vector<S> strings(const uint8_t *p,I bytes,I n) {
    require(bytes>=0 && n>=0 && n<=bytes/8); std::vector<S> out;
    while(n--) { require(bytes>=8); auto k=le(p,8); p+=8; bytes-=8; require(k<=uint64_t(bytes)); out.emplace_back(reinterpret_cast<const char*>(p),k); p+=k; bytes-=k; }
    require(bytes==0); return out;
}
struct BPE {
    std::vector<S> vocab; std::vector<int> types; std::unordered_map<S,I> ids, ranks;
    S alphabet[256]; std::unordered_map<int,int> inverse; std::vector<I> result;
    pcre2_code *regex=nullptr; bool nfc=false; S pending;
    ~BPE(){ if(regex) pcre2_code_free(regex); }
    void piece(const S &s) {
        std::vector<S> a; for(unsigned char c:s) a.push_back(alphabet[c]);
        while(a.size()>1) {
            I best=std::numeric_limits<I>::max(); size_t pos=0;
            for(size_t i=0;i+1<a.size();++i) { auto r=ranks.find(a[i]+" "+a[i+1]); if(r!=ranks.end() && r->second<best) {best=r->second;pos=i;} }
            if(best==std::numeric_limits<I>::max()) break;
            S l=a[pos],r=a[pos+1]; std::vector<S> b;
            for(size_t i=0;i<a.size();++i) { if(i+1<a.size() && a[i]==l && a[i+1]==r) {b.push_back(l+r);++i;} else b.push_back(a[i]); } a.swap(b);
        }
        for(auto &x:a) { auto i=ids.find(x); require(i!=ids.end() && types[i->second]==1); result.push_back(i->second); }
    }
};
extern "C" void *mt_bpe_open(const uint8_t *v,I vb,I vn,const uint8_t *m,I mb,I mn,const uint8_t *ty,I tb,int pre,int nfc) {
    try { auto b=std::make_unique<BPE>(); b->vocab=strings(v,vb,vn); auto merges=strings(m,mb,mn); require(vn>0 && tb/4==vn && tb%4==0 && (pre==0||pre==1));
        for(I i=0;i<vn;++i) { b->types.push_back(int(le(ty+4*i,4))); if(b->types.back()==1) b->ids.emplace(b->vocab[i],i); }
        for(I i=0;i<mn;++i) b->ranks.emplace(merges[i],i);
        int extra=256; for(int i=0;i<256;++i) { int cp=(i>=33&&i<=126)||(i>=161&&i<=172)||(i>=174&&i<=255)?i:extra++; icu::UnicodeString u; u.append(UChar32(cp)); u.toUTF8String(b->alphabet[i]); b->inverse.emplace(cp,i); }
        const char *pattern=pre==0?R"((?i:'s|'t|'re|'ve|'m|'ll|'d)|[^\r\n\p{L}\p{N}]?\p{L}+|\p{N}| ?[^\s\p{L}\p{N}]+[\r\n]*|\s*[\r\n]+|\s+(?!\S)|\s+)":R"(\p{N}|'s|'t|'re|'ve|'m|'ll|'d| ?\p{L}+| ?[^\s\p{L}\p{N}]+|\s+(?!\S)|\s+)";
        int err; PCRE2_SIZE off; b->regex=pcre2_compile(reinterpret_cast<PCRE2_SPTR>(pattern),PCRE2_ZERO_TERMINATED,PCRE2_UTF|PCRE2_UCP,&err,&off,nullptr); require(b->regex); b->nfc=nfc; return b.release();
    } catch(...) { return nullptr; }
}
extern "C" void mt_bpe_close(void *p){delete static_cast<BPE*>(p);}
extern "C" I mt_bpe_encode(void *p,const uint8_t *s,I n){try {auto &b=*static_cast<BPE*>(p); require(n>=0 && n<=1048576); S text(reinterpret_cast<const char*>(s),n); b.result.clear();
    for(int32_t i=0;i<n;) {UChar32 c; U8_NEXT(s,i,n,c); require(c>=0);}
    if(b.nfc){UErrorCode e=U_ZERO_ERROR; auto norm=icu::Normalizer2::getNFCInstance(e); require(U_SUCCESS(e)); auto u=norm->normalize(icu::UnicodeString::fromUTF8(text),e); require(U_SUCCESS(e)); text.clear();u.toUTF8String(text);}
    std::unique_ptr<pcre2_match_data,decltype(&pcre2_match_data_free)> md(pcre2_match_data_create_from_pattern(b.regex,nullptr),pcre2_match_data_free); require(bool(md));
    size_t pos=0; while(pos<text.size()){int rc=pcre2_match(b.regex,reinterpret_cast<PCRE2_SPTR>(text.data()),text.size(),pos,PCRE2_ANCHORED,md.get(),nullptr); require(rc>0); auto o=pcre2_get_ovector_pointer(md.get()); require(o[0]==pos && o[1]>pos); b.piece(text.substr(pos,o[1]-pos));pos=o[1];} return b.result.size();
    }catch(...){return -1;}}
extern "C" I mt_bpe_id(void *p,I i){auto &v=static_cast<BPE*>(p)->result;return i>=0&&uint64_t(i)<v.size()?v[i]:-1;}
// Keep incomplete UTF-8 sequences across tokens; replace malformed sequences.
static int flush(BPE &b,bool final){size_t i=0;while(i<b.pending.size()){unsigned char c=b.pending[i];size_t need=c<128?1:c>=194&&c<=223?2:c>=224&&c<=239?3:c>=240&&c<=244?4:1; if(!final&&i+need>b.pending.size())break; int32_t j=i; UChar32 cp; U8_NEXT(reinterpret_cast<const uint8_t*>(b.pending.data()),j,int32_t(b.pending.size()),cp); if(cp<0){if(std::fwrite("\xef\xbf\xbd",1,3,stdout)!=3)return -1;}else if(std::fwrite(b.pending.data()+i,1,j-i,stdout)!=size_t(j-i))return -1; i=j;} b.pending.erase(0,i);return std::fflush(stdout);}
extern "C" int mt_bpe_emit(void *p,I id){try{auto &b=*static_cast<BPE*>(p);require(id>=0&&uint64_t(id)<b.vocab.size());if(b.types[id]!=1)return 0;auto &s=b.vocab[id];for(int32_t i=0;i<int32_t(s.size());){UChar32 cp;U8_NEXT(reinterpret_cast<const uint8_t*>(s.data()),i,int32_t(s.size()),cp);auto x=b.inverse.find(cp);require(x!=b.inverse.end());b.pending+=char(x->second);}return flush(b,false);}catch(...){return -1;}}
extern "C" int mt_bpe_finish(void *p){try{return flush(*static_cast<BPE*>(p),true);}catch(...){return -1;}}
