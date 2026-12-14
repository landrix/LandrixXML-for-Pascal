<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:map="http://www.w3.org/2005/xpath-functions/map">
  <xsl:template match="/">
    <out><xsl:value-of select="map:size(map:merge((map{1: 1}, map{1: 2}), map{'duplicates': 'reject'}))"/></out>
  </xsl:template>
</xsl:stylesheet>
