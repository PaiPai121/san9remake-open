/* The same installed Godot4.7 C ABI as pixels_extension.c, scoped to video. */
#include "../engine/gdextension_interface.h"
#include "movie_video.h"
#include <stdlib.h>
#include <string.h>
typedef struct {uintptr_t data[2];} Packed;
typedef struct {San9MovieVideo *movie;} Instance;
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
static GDExtensionTypeFromVariantConstructorFunc to_bytes;
static GDExtensionVariantFromTypeConstructorFunc from_int,from_bool,from_bytes;
static GDExtensionPtrConstructor bytes_new,string_new;
static GDExtensionPtrDestructor bytes_destroy,name_destroy,string_destroy;
static GDExtensionPtrBuiltInMethod bytes_size,bytes_resize;
enum {OPEN,NEXT,RGB,WIDTH,HEIGHT,TIME,DURATION,CLOSE};
typedef struct {const char *name;int id,count;GDExtensionVariantType result;} Method;
static const Method methods[]={
    {"open_source",OPEN,1,GDEXTENSION_VARIANT_TYPE_BOOL},
    {"next_frame",NEXT,0,GDEXTENSION_VARIANT_TYPE_INT},
    {"rgb24",RGB,0,GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY},
    {"width",WIDTH,0,GDEXTENSION_VARIANT_TYPE_INT},{"height",HEIGHT,0,GDEXTENSION_VARIANT_TYPE_INT},
    {"time_usec",TIME,0,GDEXTENSION_VARIANT_TYPE_INT},{"duration_usec",DURATION,0,GDEXTENSION_VARIANT_TYPE_INT},
    {"close_source",CLOSE,0,GDEXTENSION_VARIANT_TYPE_NIL}
};
static void call(void *userdata,GDExtensionClassInstancePtr pointer,const GDExtensionConstVariantPtr *args,
    GDExtensionInt count,GDExtensionVariantPtr result,GDExtensionCallError *error) {
    const Method *method=userdata;Instance *instance=pointer;
    error->error=GDEXTENSION_CALL_OK;
    if (count!=method->count) {error->error=count<method->count?GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS:GDEXTENSION_CALL_ERROR_TOO_MANY_ARGUMENTS;error->expected=method->count;nil_new(result);return;}
    int64_t value=0;
    switch (method->id) {
        case OPEN: {
            Packed source;to_bytes(&source,(void *)args[0]);int64_t size;bytes_size(&source,NULL,&size,0);
            san9_movie_video_close(instance->movie);
            instance->movie=size>0?san9_movie_video_open(bytes_read(&source,0),(size_t)size):NULL;
            bytes_destroy(&source);GDExtensionBool ok=instance->movie!=NULL;from_bool(result,&ok);return;
        }
        case CLOSE:san9_movie_video_close(instance->movie);instance->movie=NULL;nil_new(result);return;
        case NEXT:value=san9_movie_video_next(instance->movie);break;
        case WIDTH:value=san9_movie_video_width(instance->movie);break;
        case HEIGHT:value=san9_movie_video_height(instance->movie);break;
        case TIME:value=san9_movie_video_time_us(instance->movie);break;
        case DURATION:value=san9_movie_video_duration_us(instance->movie);break;
        case RGB: {
            Packed array;bytes_new(&array,NULL);
            const uint8_t *rgb=san9_movie_video_rgb(instance->movie);
            int64_t length=rgb?(int64_t)san9_movie_video_width(instance->movie)*san9_movie_video_height(instance->movie)*3:0;
            const void *resize_args[]={&length};int64_t status;bytes_resize(&array,resize_args,&status,1);
            if(length)memcpy(bytes_write(&array,0),rgb,(size_t)length);
            from_bytes(result,&array);bytes_destroy(&array);return;
        }
    }
    from_int(result,&value);
}
static GDExtensionObjectPtr create(void *unused,GDExtensionBool postinitialize) {
    (void)unused;Instance *instance=calloc(1,sizeof(*instance));if(!instance)return NULL;
    GDExtensionObjectPtr object=object_new(&parent_name);instance_set(object,&class_name,instance);
    if(postinitialize){int64_t what=0;GDExtensionBool reversed=0;const void *args[]={&what,&reversed};object_call(notification,object,args,NULL);}
    return object;
}
static void destroy(void *unused,GDExtensionClassInstancePtr pointer) {(void)unused;Instance *instance=pointer;san9_movie_video_close(instance->movie);free(instance);}
static GDExtensionPropertyInfo property(GDExtensionVariantType type) {return (GDExtensionPropertyInfo){type,&empty_name,&empty_name,0,&empty_string,6};}
static void initialize(void *unused,GDExtensionInitializationLevel level) {
    (void)unused;if(level!=GDEXTENSION_INITIALIZATION_SCENE)return;
    name_new(&class_name,"San9MovieVideo");name_new(&parent_name,"RefCounted");name_new(&empty_name,"");string_new(&empty_string,NULL);
    GDExtensionClassCreationInfo6 info={0};info.is_exposed=1;info.create_instance_func=create;info.free_instance_func=destroy;
    class_register(library,&class_name,&parent_name,&info);
    for(size_t i=0;i<sizeof(methods)/sizeof(methods[0]);i++) {
        const Method *m=&methods[i];uintptr_t name;name_new(&name,m->name);
        GDExtensionPropertyInfo argument=property(GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY),ret=property(m->result);
        GDExtensionClassMethodArgumentMetadata metadata=0;
        GDExtensionClassMethodInfo binding={0};binding.name=&name;binding.method_userdata=(void *)m;binding.call_func=call;
        binding.method_flags=GDEXTENSION_METHOD_FLAG_NORMAL;binding.has_return_value=m->result!=GDEXTENSION_VARIANT_TYPE_NIL;
        binding.return_value_info=&ret;binding.argument_count=m->count;binding.arguments_info=&argument;binding.arguments_metadata=&metadata;
        method_register(library,&class_name,&binding);name_destroy(&name);
    }
}
static void deinitialize(void *unused,GDExtensionInitializationLevel level) {
    (void)unused;if(level!=GDEXTENSION_INITIALIZATION_SCENE)return;
    class_unregister(library,&class_name);name_destroy(&class_name);name_destroy(&parent_name);name_destroy(&empty_name);string_destroy(&empty_string);
}
__attribute__((visibility("default")))
GDExtensionBool san9_movie_video_init(GDExtensionInterfaceGetProcAddress get,GDExtensionClassLibraryPtr lib,GDExtensionInitialization *init) {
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
    to_bytes=to(GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY);
    from_int=from(GDEXTENSION_VARIANT_TYPE_INT);from_bool=from(GDEXTENSION_VARIANT_TYPE_BOOL);from_bytes=from(GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY);
    bytes_new=constructor(GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY,0);string_new=constructor(GDEXTENSION_VARIANT_TYPE_STRING,0);
    bytes_destroy=destructor(GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY);name_destroy=destructor(GDEXTENSION_VARIANT_TYPE_STRING_NAME);string_destroy=destructor(GDEXTENSION_VARIANT_TYPE_STRING);
    uintptr_t name,object;name_new(&name,"size");bytes_size=builtin(GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY,&name,3173160232);name_destroy(&name);
    name_new(&name,"resize");bytes_resize=builtin(GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY,&name,848867239);name_destroy(&name);
    name_new(&name,"notification");name_new(&object,"Object");notification=method(&object,&name,4023243586);name_destroy(&name);name_destroy(&object);
    init->minimum_initialization_level=GDEXTENSION_INITIALIZATION_SCENE;init->userdata=NULL;init->initialize=initialize;init->deinitialize=deinitialize;
    return 1;
}
