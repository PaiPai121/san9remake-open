/* Thin Godot 4.7 C ABI binding for the measured pixel bottleneck.
 * Opaque engine values use the sizes dumped by the installed Godot binary.
 * Game rules and resource decoding remain in the source-bound GDScript modules.
 */
#include "../engine/gdextension_interface.h"
#include "pixel_kernels.h"
#include <stdlib.h>
#include <string.h>

typedef struct { uintptr_t data[2]; } Packed;
typedef struct { San9Pixels pixels; } Instance;
static GDExtensionClassLibraryPtr library;
static uintptr_t class_name,parent_name,empty_name,empty_string;
static GDExtensionInterfaceStringNameNewWithUtf8Chars name_new;
static GDExtensionInterfaceClassdbConstructObject3 object_new;
static GDExtensionInterfaceObjectSetInstance instance_set;
static GDExtensionInterfaceClassdbRegisterExtensionClass6 class_register;
static GDExtensionInterfaceClassdbRegisterExtensionClassMethod method_register;
static GDExtensionInterfaceClassdbUnregisterExtensionClass class_unregister;
static GDExtensionInterfaceVariantNewNil nil_new;
static GDExtensionInterfacePackedByteArrayOperatorIndex bytes_write;
static GDExtensionInterfacePackedByteArrayOperatorIndexConst bytes_read;
static GDExtensionInterfaceObjectMethodBindPtrcall object_call;
static GDExtensionMethodBindPtr notification;
static GDExtensionTypeFromVariantConstructorFunc to_int,to_bool,to_point,to_rect,to_bytes;
static GDExtensionVariantFromTypeConstructorFunc from_int,from_bytes,from_bool;
static GDExtensionPtrConstructor bytes_new,string_new;
static GDExtensionPtrDestructor bytes_destroy,name_destroy,string_destroy;
static GDExtensionPtrBuiltInMethod bytes_size,bytes_resize;

enum { RESIZE,FILL,SNAPSHOT,PIXEL,BLIT,MASK,LAND,COPY555,OCCLUSION,RGB8,EXPAND_RGBA,MAP_RGB555 };
typedef struct {const char *name;int id,count;GDExtensionVariantType result,args[14];} Method;
#define I GDEXTENSION_VARIANT_TYPE_INT
#define B GDEXTENSION_VARIANT_TYPE_BOOL
#define P GDEXTENSION_VARIANT_TYPE_VECTOR2I
#define R GDEXTENSION_VARIANT_TYPE_RECT2I
#define A GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY
#define N GDEXTENSION_VARIANT_TYPE_NIL
static const Method methods[]={
    {"resize",RESIZE,1,B,{P}}, {"fill_word",FILL,1,N,{I}}, {"snapshot",SNAPSHOT,0,A,{N}},
    {"pixel",PIXEL,1,I,{P}}, {"blit_indexed",BLIT,10,B,{A,I,P,A,P,I,I,B,I,I}},
    {"blit_masked_region",MASK,9,B,{A,I,A,I,P,A,A,P,B}},
    {"blit_land",LAND,13,B,{A,I,I,I,A,I,A,A,R,P,P,P,B}},
    {"blit_rgb555_key_zero",COPY555,4,B,{A,I,P,P}},
    {"blit_unit_occlusion",OCCLUSION,7,B,{A,I,P,A,P,I,B}},
    {"rgb8",RGB8,0,A,{N}},
    {"expand_rgba",EXPAND_RGBA,2,A,{A,A}},
    {"map_rgb555",MAP_RGB555,2,A,{A,A}},
};
#undef I
#undef B
#undef P
#undef R
#undef A
#undef N
static int64_t integer(GDExtensionConstVariantPtr value){int64_t result;to_int(&result,(void*)value);return result;}
static int boolean(GDExtensionConstVariantPtr value){GDExtensionBool result;to_bool(&result,(void*)value);return result;}
static San9Point point(GDExtensionConstVariantPtr value){San9Point result;to_point(&result,(void*)value);return result;}
static San9Rect rect(GDExtensionConstVariantPtr value){San9Rect result;to_rect(&result,(void*)value);return result;}
static San9Bytes packed(GDExtensionConstVariantPtr value,Packed *storage){
    to_bytes(storage,(void*)value);int64_t size;bytes_size(storage,NULL,&size,0);
    return (San9Bytes){size?bytes_read(storage,0):NULL,(size_t)size};
}
static void call(void *userdata,GDExtensionClassInstancePtr pointer,const GDExtensionConstVariantPtr *args,
    GDExtensionInt count,GDExtensionVariantPtr result,GDExtensionCallError *error){
    const Method *method=userdata;Instance *instance=pointer;San9Pixels *s=&instance->pixels;
    error->error=GDEXTENSION_CALL_OK;
    if(count!=method->count){error->error=count<method->count?GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS:GDEXTENSION_CALL_ERROR_TOO_MANY_ARGUMENTS;error->expected=method->count;nil_new(result);return;}
    Packed storage[4];int used=0;int ok=1;
    #define BYTES(index) packed(args[index],&storage[used++])
    switch(method->id){
        case RESIZE:ok=san9_resize(s,point(args[0]));break;
        case FILL:san9_fill(s,(uint16_t)integer(args[0]));break;
        case EXPAND_RGBA:case MAP_RGB555:{
            San9Bytes source=BYTES(0);
            San9Bytes colors=BYTES(1);
            Packed output;
            bytes_new(&output,NULL);
            int indexed=method->id==EXPAND_RGBA;
            size_t pixels=indexed?source.size:source.size/3;
            int valid=indexed?colors.size==256*4:(colors.size==3*32*4 && source.size%3==0);
            if(valid && pixels && pixels<=INT64_MAX/4){
                int64_t length=(int64_t)pixels*(indexed?4:2), status;
                const void *resize_args[]={&length};
                bytes_resize(&output,resize_args,&status,1);
                if(status==0){
                    uint8_t *dst=bytes_write(&output,0);
                    if(indexed){
                        for(size_t i=0;i<pixels;i++)
                            memcpy(dst+4*i,colors.data+4*source.data[i],4);
                    }else{
                        // Three 32-entry tables already contain the shifted RGB555 lanes.
                        uint32_t lanes[3][32];
                        memcpy(lanes,colors.data,sizeof(lanes));
                        for(size_t i=0;i<pixels;i++){
                            const uint8_t *rgb=source.data+3*i;
                            uint16_t word=lanes[0][rgb[0]>>3]|lanes[1][rgb[1]>>3]|lanes[2][rgb[2]>>3];
                            dst[2*i]=word&255;
                            dst[2*i+1]=word>>8;
                        }
                    }
                }
            }
            from_bytes(result,&output);
            bytes_destroy(&output);
            bytes_destroy(&storage[0]);
            bytes_destroy(&storage[1]);
            return;
        }
        case SNAPSHOT:case RGB8:{
            Packed array;bytes_new(&array,NULL);int64_t length=(int64_t)s->width*s->height*(method->id==RGB8?3:2);
            const void *resize_args[]={&length};int64_t resize_result;bytes_resize(&array,resize_args,&resize_result,1);
            if(length){uint8_t *out=bytes_write(&array,0);for(size_t i=0;i<(size_t)s->width*s->height;i++){
                uint16_t word=s->words[i];
                if(method->id==RGB8){out[3*i]=(word>>7)&248;out[3*i+1]=(word>>2)&248;out[3*i+2]=(word<<3)&248;}
                else{out[2*i]=word&255;out[2*i+1]=word>>8;}
            }}
            from_bytes(result,&array);bytes_destroy(&array);return;
        }
        case PIXEL:{San9Point p=point(args[0]);if(p.x<0||p.y<0||p.x>=s->width||p.y>=s->height){error->error=GDEXTENSION_CALL_ERROR_INVALID_ARGUMENT;nil_new(result);return;}
            int64_t word=s->words[(size_t)p.y*s->width+p.x];from_int(result,&word);return;}
        case BLIT:{San9Bytes source=BYTES(0),colors=BYTES(3);
            ok=san9_blit(s,source,integer(args[1]),point(args[2]),colors,point(args[4]),integer(args[5]),integer(args[6]),boolean(args[7]),integer(args[8]),(uint32_t)integer(args[9]));break;}
        case MASK:{San9Bytes source=BYTES(0),mask=BYTES(2),colors=BYTES(5),weights=BYTES(6);
            ok=san9_mask(s,source,integer(args[1]),mask,integer(args[3]),point(args[4]),colors,weights,point(args[7]),boolean(args[8]));break;}
        case LAND:{San9Bytes source=BYTES(0),mask=BYTES(4),colors=BYTES(6),weights=BYTES(7);
            ok=san9_land(s,source,integer(args[1]),integer(args[2]),integer(args[3]),mask,integer(args[5]),colors,weights,rect(args[8]),point(args[9]),point(args[10]),point(args[11]),boolean(args[12]));break;}
        case COPY555:{San9Bytes source=BYTES(0);ok=san9_copy555(s,source,integer(args[1]),point(args[2]),point(args[3]));break;}
        case OCCLUSION:{San9Bytes source=BYTES(0),colors=BYTES(3);ok=san9_unit_occlusion(s,source,integer(args[1]),point(args[2]),colors,point(args[4]),integer(args[5]),boolean(args[6]));break;}
    }
    #undef BYTES
    for(int i=0;i<used;i++)bytes_destroy(&storage[i]);
    if(method->result==GDEXTENSION_VARIANT_TYPE_BOOL){
        GDExtensionBool value=ok;from_bool(result,&value);
    }else nil_new(result);
}
static GDExtensionObjectPtr create(void *unused,GDExtensionBool postinitialize){
    (void)unused;Instance *instance=calloc(1,sizeof(Instance));if(!instance)return NULL;
    GDExtensionObjectPtr object=object_new(&parent_name);instance_set(object,&class_name,instance);
    if(postinitialize){int64_t what=0;GDExtensionBool reversed=0;const void *args[]={&what,&reversed};object_call(notification,object,args,NULL);}
    return object;
}
static void destroy(void *unused,GDExtensionClassInstancePtr pointer){(void)unused;Instance *instance=pointer;free(instance->pixels.words);free(instance);}
static GDExtensionPropertyInfo property(GDExtensionVariantType type){return (GDExtensionPropertyInfo){type,&empty_name,&empty_name,0,&empty_string,6};}
static void initialize(void *unused,GDExtensionInitializationLevel level){
    (void)unused;if(level!=GDEXTENSION_INITIALIZATION_SCENE)return;
    name_new(&class_name,"San9PixelSurface");name_new(&parent_name,"RefCounted");name_new(&empty_name,"");string_new(&empty_string,NULL);
    GDExtensionClassCreationInfo6 info={0};info.is_exposed=1;info.create_instance_func=create;info.free_instance_func=destroy;
    class_register(library,&class_name,&parent_name,&info);
    for(size_t i=0;i<sizeof(methods)/sizeof(methods[0]);i++){
        const Method *method=&methods[i];uintptr_t name;name_new(&name,method->name);
        GDExtensionPropertyInfo arguments[14],ret=property(method->result);
        GDExtensionClassMethodArgumentMetadata metadata[14]={0};
        for(int j=0;j<method->count;j++)arguments[j]=property(method->args[j]);
        GDExtensionClassMethodInfo binding={0};binding.name=&name;binding.method_userdata=(void*)method;binding.call_func=call;
        binding.method_flags=GDEXTENSION_METHOD_FLAG_NORMAL;binding.has_return_value=method->result!=GDEXTENSION_VARIANT_TYPE_NIL;
        binding.return_value_info=&ret;binding.argument_count=method->count;binding.arguments_info=arguments;binding.arguments_metadata=metadata;
        method_register(library,&class_name,&binding);name_destroy(&name);
    }
}
static void deinitialize(void *unused,GDExtensionInitializationLevel level){
    (void)unused;if(level!=GDEXTENSION_INITIALIZATION_SCENE)return;
    class_unregister(library,&class_name);name_destroy(&class_name);name_destroy(&parent_name);name_destroy(&empty_name);string_destroy(&empty_string);
}
#if defined(_WIN32)
__declspec(dllexport)
#else
__attribute__((visibility("default")))
#endif
GDExtensionBool san9_pixels_init(GDExtensionInterfaceGetProcAddress get,GDExtensionClassLibraryPtr lib,GDExtensionInitialization *init){
    library=lib;
    #define LOAD(variable,type,name) variable=(type)get(name)
    LOAD(name_new,GDExtensionInterfaceStringNameNewWithUtf8Chars,"string_name_new_with_utf8_chars");
    LOAD(object_new,GDExtensionInterfaceClassdbConstructObject3,"classdb_construct_object3");
    LOAD(instance_set,GDExtensionInterfaceObjectSetInstance,"object_set_instance");
    LOAD(class_register,GDExtensionInterfaceClassdbRegisterExtensionClass6,"classdb_register_extension_class6");
    LOAD(method_register,GDExtensionInterfaceClassdbRegisterExtensionClassMethod,"classdb_register_extension_class_method");
    LOAD(class_unregister,GDExtensionInterfaceClassdbUnregisterExtensionClass,"classdb_unregister_extension_class");
    LOAD(nil_new,GDExtensionInterfaceVariantNewNil,"variant_new_nil");
    LOAD(bytes_write,GDExtensionInterfacePackedByteArrayOperatorIndex,"packed_byte_array_operator_index");
    LOAD(bytes_read,GDExtensionInterfacePackedByteArrayOperatorIndexConst,"packed_byte_array_operator_index_const");
    LOAD(object_call,GDExtensionInterfaceObjectMethodBindPtrcall,"object_method_bind_ptrcall");
    GDExtensionInterfaceGetVariantFromTypeConstructor from=(GDExtensionInterfaceGetVariantFromTypeConstructor)get("get_variant_from_type_constructor");
    GDExtensionInterfaceGetVariantToTypeConstructor to=(GDExtensionInterfaceGetVariantToTypeConstructor)get("get_variant_to_type_constructor");
    GDExtensionInterfaceVariantGetPtrConstructor constructor=(GDExtensionInterfaceVariantGetPtrConstructor)get("variant_get_ptr_constructor");
    GDExtensionInterfaceVariantGetPtrDestructor destructor=(GDExtensionInterfaceVariantGetPtrDestructor)get("variant_get_ptr_destructor");
    GDExtensionInterfaceVariantGetPtrBuiltinMethod builtin=(GDExtensionInterfaceVariantGetPtrBuiltinMethod)get("variant_get_ptr_builtin_method");
    GDExtensionInterfaceClassdbGetMethodBind method=(GDExtensionInterfaceClassdbGetMethodBind)get("classdb_get_method_bind");
    #undef LOAD
    to_int=to(GDEXTENSION_VARIANT_TYPE_INT);to_bool=to(GDEXTENSION_VARIANT_TYPE_BOOL);to_point=to(GDEXTENSION_VARIANT_TYPE_VECTOR2I);to_rect=to(GDEXTENSION_VARIANT_TYPE_RECT2I);to_bytes=to(GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY);
    from_int=from(GDEXTENSION_VARIANT_TYPE_INT);from_bool=from(GDEXTENSION_VARIANT_TYPE_BOOL);from_bytes=from(GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY);
    bytes_new=constructor(GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY,0);string_new=constructor(GDEXTENSION_VARIANT_TYPE_STRING,0);
    bytes_destroy=destructor(GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY);name_destroy=destructor(GDEXTENSION_VARIANT_TYPE_STRING_NAME);string_destroy=destructor(GDEXTENSION_VARIANT_TYPE_STRING);
    uintptr_t name,object;name_new(&name,"size");bytes_size=builtin(GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY,&name,3173160232);name_destroy(&name);
    name_new(&name,"resize");bytes_resize=builtin(GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY,&name,848867239);name_destroy(&name);
    name_new(&name,"notification");name_new(&object,"Object");notification=method(&object,&name,4023243586);name_destroy(&name);name_destroy(&object);
    init->minimum_initialization_level=GDEXTENSION_INITIALIZATION_SCENE;init->userdata=NULL;init->initialize=initialize;init->deinitialize=deinitialize;
    return 1;
}
