<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:map-entry with select and xsl:fallback as its only content. -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <xsl:variable name="m" as="map(*)">
      <xsl:map-entry key="1" select="2"><xsl:fallback><fallback/></xsl:fallback></xsl:map-entry>
    </xsl:variable>
    <out><xsl:value-of select="$m(1)"/></out>
  </xsl:template>
</xsl:stylesheet>
