<?xml version="1.0" encoding="UTF-8"?>
<!-- byte-order-mark in fn:serialize: the html method writes the mark only
     with the encoding UTF-8, xml and xhtml always (the first code point) -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:map="http://www.w3.org/2005/xpath-functions/map" exclude-result-prefixes="map">
  <xsl:variable name="r"><html/></xsl:variable>
  <xsl:template match="/">
    <out>
      <xsl:for-each select="map{}, map{'encoding': 'UTF-8'}, map{'encoding': 'utf8'}">
        <xsl:variable name="p" select="map:put(., 'byte-order-mark', true())"/>
        <e><xsl:value-of select="for $m in ('html', 'xml', 'xhtml') return
          string-to-codepoints(serialize($r, map:put($p, 'method', $m)))[1]"/></e>
      </xsl:for-each>
    </out>
  </xsl:template>
</xsl:stylesheet>
