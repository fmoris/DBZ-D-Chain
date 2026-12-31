#!/usr/bin/env python
import struct
import json
import os
import argparse

def optimize_glb(input_path, output_path, mapping):
    if not os.path.exists(input_path):
        raise FileNotFoundError(f"El archivo de entrada no existe: {input_path}")
        
    print(f"Leyendo GLB binario desde: {input_path}...")
    with open(input_path, "rb") as f:
        # Header
        magic = f.read(4)
        if magic != b"glTF":
            raise ValueError("No es un archivo GLB válido (cabecera incorrecta).")
        version = struct.unpack("<I", f.read(4))[0]
        length = struct.unpack("<I", f.read(4))[0]
        
        # JSON Chunk
        json_len = struct.unpack("<I", f.read(4))[0]
        json_type = f.read(4)
        if json_type != b"JSON":
            raise ValueError("El primer chunk del GLB no es JSON.")
        json_data = f.read(json_len)
        
        # Binary Chunk (datos geométricos y de texturas)
        bin_chunk = f.read()
        
    gltf = json.loads(json_data.decode("utf-8"))
    
    # Renombrar nodos según el diccionario de mapeo
    nodes = gltf.get("nodes", [])
    renamed_count = 0
    for node in nodes:
        name = node.get("name", "")
        # Buscar coincidencias en la lista de mapeo
        for key, new_name in mapping.items():
            # Soporta coincidencia exacta o coincidencia por sufijo
            if name == key or name.endswith(key):
                node["name"] = new_name
                renamed_count += 1
                break
                
    print(f"Nodos renombrados exitosamente en el JSON: {renamed_count}")
    
    # Serializar JSON de vuelta y rellenar a 4 bytes de alineación
    new_json_data = json.dumps(gltf, separators=(',', ':')).encode("utf-8")
    json_padding = (4 - (len(new_json_data) % 4)) % 4
    new_json_data += b" " * json_padding
    new_json_len = len(new_json_data)
    
    # Reconstruir longitud total
    total_len = 12 + 8 + new_json_len + len(bin_chunk)
    
    print(f"Escribiendo nuevo GLB en: {output_path}...")
    with open(output_path, "wb") as f:
        f.write(b"glTF")
        f.write(struct.pack("<I", version))
        f.write(struct.pack("<I", total_len))
        
        # JSON Chunk
        f.write(struct.pack("<I", new_json_len))
        f.write(b"JSON")
        f.write(new_json_data)
        
        # BIN Chunk
        f.write(bin_chunk)
        
    print("¡Proceso de optimización directa completado exitosamente!")

def main():
    parser = argparse.ArgumentParser(description="Optimizador binario directo de huesos GLB para Godot 4.x")
    parser.add_argument("-i", "--input", required=True, help="Ruta al GLB original de entrada")
    parser.add_argument("-o", "--output", required=True, help="Ruta al GLB optimizado de salida")
    parser.add_argument("-m", "--mapping", required=True, help="Ruta al archivo JSON de mapeo de huesos")
    
    args = parser.parse_args()
    
    if not os.path.exists(args.mapping):
        print(f"Error: No se encontró el archivo de mapeo JSON en: {args.mapping}")
        return
        
    with open(args.mapping, "r", encoding="utf-8") as f:
        mapping = json.load(f)
        
    try:
        optimize_glb(args.input, args.output, mapping)
    except Exception as e:
        print(f"Error durante la optimización: {str(e)}")

if __name__ == "__main__":
    main()
