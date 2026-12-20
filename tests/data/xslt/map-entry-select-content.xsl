<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:map-entry with select and content is XTSE3280 (xsl:fallback alone: case map-entry-fallback). -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <xsl:variable name="m" as="map(*)">
      <xsl:map-entry key="1" select="2"><x/></xsl:map-entry>
    </xsl:variable>
    <out><xsl:value-of select="$m(1)"/></out>
  </xsl:template>
</xsl:stylesheet>
