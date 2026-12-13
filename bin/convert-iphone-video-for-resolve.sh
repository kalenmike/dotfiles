#!/bin/bash

# Ensure a directory is provided
if [ -z "$1" ]; then
    echo "Usage: $0 /path/to/input_folder"
    exit 1
fi

INPUT_DIR="$1"
OUTPUT_DIR="${INPUT_DIR}/converted"
TOTAL_ESTIMATED_BYTES=0

# Create array to store valid files
declare -a FILES

# Scan files and calculate estimated size based on duration and DNxHR-LB bitrate (~45 Mbps for 1080p, ~180 Mbps for 4K)
for file in "$INPUT_DIR"/*.MOV "$INPUT_DIR"/*.mov; do
    [ -e "$file" ] || continue
    FILES+=("$file")
    
    # Get duration in seconds using ffprobe
    DURATION=$(ffprobe -v error -show_entries format=duration -of default=noprint_wrappers=1:nokey=1 "$file")
    
    if [ -n "$DURATION" ]; then
        # Check resolution and strip out trailing whitespace/newlines
        HEIGHT=$(ffprobe -v error -select_streams v:0 -show_entries stream=height -of default=noprint_wrappers=1:nokey=1 "$file" | head -n 1 | tr -d '[:space:]')
        
        if [ -n "$HEIGHT" ] && [ "$HEIGHT" -ge 2160 ]; then
            BITRATE_MBPS=180 # 4K estimate
        else
            BITRATE_MBPS=45  # 1080p estimate
        fi
        
        # (Bitrate in Mbps * Duration in seconds) / 8 = Size in Megabytes
        FILE_EST_MB=$(echo "$BITRATE_MBPS * $DURATION / 8" | bc -l)
        FILE_EST_BYTES=$(echo "$FILE_EST_MB * 1024 * 1024" | bc -l | awk '{print int($1)}')
        TOTAL_ESTIMATED_BYTES=$((TOTAL_ESTIMATED_BYTES + FILE_EST_BYTES))
    fi
done

if [ ${#FILES[@]} -eq 0 ]; then
    echo "No .MOV files found in $INPUT_DIR"
    exit 0
fi

# Convert total estimated size to human-readable format
TOTAL_EST_GB=$(echo "scale=2; $TOTAL_ESTIMATED_BYTES / 1024 / 1024 / 1024" | bc -l)
TOTAL_EST_MB=$(echo "scale=2; $TOTAL_ESTIMATED_BYTES / 1024 / 1024" | bc -l)

echo "Found ${#FILES[@]} file(s) to convert."
if (( $(echo "$TOTAL_EST_GB > 1.0" | bc -l) )); then
    echo "Estimated total converted size: ${TOTAL_EST_GB} GB"
else
    echo "Estimated total converted size: ${TOTAL_EST_MB} MB"
fi

read -p "Do you want to proceed with the conversion? (y/N): " choice
case "$choice" in 
    y|Y )
        mkdir -p "$OUTPUT_DIR"
        for file in "${FILES[@]}"; do
            filename=$(basename "$file")
            echo "Converting: $filename..."
            ffmpeg -y -i "$file" -c:v dnxhd -profile:v dnxhr_lb -pix_fmt yuv422p -c:a pcm_s16le "${OUTPUT_DIR}/${filename}"
        done
        echo "All conversions complete! Files saved in: $OUTPUT_DIR"
        ;;
    * )
        echo "Conversion cancelled."
        exit 0
        ;;
esac
