// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Flaeli (Dragon Silicon)
#include "Vcpu6502.h"
#include <array>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <stdexcept>
#include <vector>
#include <string>
using Bytes=std::vector<unsigned char>;
struct Reader {
    Bytes b; size_t i=0;
    explicit Reader(const std::string& path) { std::ifstream f(path,std::ios::binary); if(!f) throw std::runtime_error(path); b.assign(std::istreambuf_iterator<char>(f),{}); }
    int u8(){return b.at(i++);} int u16(){int l=u8();return l+256*u8();}
};
struct State {
    int pc,s,a,x,y,p; std::vector<std::pair<int,int>> ram;
    explicit State(Reader& r):pc(r.u16()),s(r.u8()),a(r.u8()),x(r.u8()),y(r.u8()),p(r.u8()) {
        for(int n=r.u8();n--;){ int addr=r.u16();ram.emplace_back(addr,r.u8()); }
    }
};
static std::array<unsigned char,65536> mem;
static Vcpu6502 cpu;
static void tick(){cpu.clk=1;cpu.eval();cpu.clk=0;cpu.eval();}
static void require(bool test,const char *why){if(!test)throw std::runtime_error(why);}
static void start(int pc,int p){cpu.seed_pc=pc;cpu.seed_a=9;cpu.seed_s=0xff;cpu.seed_x=1;cpu.seed_y=0;cpu.seed_p=p;
    cpu.reset=1;cpu.eval();tick();cpu.reset=0;cpu.seed=1;cpu.eval();tick();cpu.seed=0;cpu.eval();}
static void bus(int a,bool write=false){cpu.eval();require(cpu.addr==a && (!cpu.rw)==write,"directed bus");
    int d=mem[a];if(write)mem[a]=cpu.dout;tick();cpu.din=d;cpu.eval();}
static void asynchronous_inputs(){
    // A write commits despite RDY=0; the next read is frozen, and a pulse
    // between CPU enables must not be captured by the NMI edge detector.
    mem[0x8000]=0x85;mem[0x8001]=0x21;mem[0x8002]=0xea;mem[0x8003]=0xea;
    start(0x8000,0x24);bus(0x8000);bus(0x8001);cpu.rdy=0;bus(0x21,true);
    require(mem[0x21]==9 && cpu.sync && cpu.addr==0x8002,"write-only RDY bypass");
    for(int i=0;i<4;i++){tick();require(cpu.addr==0x8002 && cpu.sync,"RDY read hold");}
    cpu.phi=0;cpu.nmi=1;tick();cpu.nmi=0;tick();cpu.phi=1;cpu.rdy=1;
    bus(0x8002);bus(0x8003);bus(0x8003);bus(0x8004);require(cpu.sync && cpu.addr==0x8004,"sub-phi NMI");
    // One-cycle IRQ at the first branch poll must survive a page crossing.
    mem[0x80fd]=0x90;mem[0x80fe]=2;mem[0x8101]=0xea;
    start(0x80fd,0x20);cpu.irq=1;bus(0x80fd);cpu.irq=0;bus(0x80fe);bus(0x80ff);bus(0x8001);
    bus(0x8101);bus(0x8101);bus(0x1ff,true);bus(0x1fe,true);bus(0x1fd,true);bus(0xfffe);bus(0xffff);
    require(mem[0x1ff]==0x81 && mem[0x1fe]==1 && mem[0x1fd]==0x20,"IRQ frame");
    std::puts("PASS RDY writes/reads, sub-phi NMI, pulsed IRQ on crossing branch");
}
int main(int argc,char**argv){
    if(argc!=2) return 2;
    cpu.clk=0; cpu.rdy=1;cpu.phi=1;cpu.nmi=cpu.irq=cpu.reset=0;
    asynchronous_inputs();
    unsigned total=0,pass=0;
    for(int op=0;op<256;op++){
        char name[16];std::snprintf(name,sizeof name,"/%02x.bin",op);Reader r(std::string(argv[1])+name);
        if(r.u8()!='D'||r.u8()!='S'||r.u8()!='V'||r.u8()!='1'||r.u8()!=op||r.u16()!=10000||r.u16()!=0) return 2;
        unsigned good=0;
        for(int k=0;k<10000;k++){
            State s(r),f(r);for(auto [addr,v]:s.ram) mem[addr]=v;
            if(op==0xab){
                // Deliberate deviation: the pinned vectors use LXA magic $EE; the RP2A03 behaves as $FF
                // (blargg instr_test-v5 03-immediate). Check the NES rule on every case: A=X=operand.
                const int v=mem[(s.pc+1)&0xffff];f.a=f.x=v;f.p=(f.p&~0x82)|(v&0x80)|(v?0:2);
            }
            cpu.seed_pc=s.pc;cpu.seed_a=s.a;cpu.seed_s=s.s;cpu.seed_x=s.x;cpu.seed_y=s.y;cpu.seed_p=s.p;
            cpu.seed=1;cpu.eval();tick();cpu.seed=0;cpu.eval();bool ok=true;
            for(int j=0,len=r.u8();j<len;j++){
                int ea=r.u16(),ed=r.u8(),ew=r.u8();int addr=cpu.addr,w=!cpu.rw,data=w?cpu.dout:mem[addr];
                if(addr!=ea||data!=ed||w!=ew||cpu.sync!=(j==0)){
                    if(ok && good==k) std::printf("%02x#%d bus%d got %04x %02x %d sync=%d expected %04x %02x %d\n",op,k,j,addr,data,w,cpu.sync,ea,ed,ew);
                    ok=false;
                }
                if(w)mem[addr]=data;tick();cpu.din=data;cpu.eval();
            }
            const bool jam=(op&15)==2 && op!=0x82 && op!=0xa2 && op!=0xc2 && op!=0xe2;
            if(cpu.sync==jam || f.pc!=cpu.end_pc || f.a!=cpu.end_a || f.x!=cpu.end_x || f.y!=cpu.end_y || f.s!=cpu.end_s || f.p!=cpu.end_p){
                if(ok && good==k) std::printf("%02x#%d end PC/S/A/X/Y/P got %04x %02x %02x %02x %02x %02x expected %04x %02x %02x %02x %02x %02x\n",op,k,cpu.end_pc,cpu.end_s,cpu.end_a,cpu.end_x,cpu.end_y,cpu.end_p,f.pc,f.s,f.a,f.x,f.y,f.p);
                ok=false;
            }
            for(auto [addr,v]:f.ram)if(mem[addr]!=v)ok=false;
            good+=ok;
        }
        if(r.i!=r.b.size())return 2;
        std::printf("OP %02x %u/10000\n",op,good);std::fflush(stdout);total+=10000;pass+=good;
    }
    std::printf("TOTAL %u/%u\n",pass,total);return pass!=total;
}
