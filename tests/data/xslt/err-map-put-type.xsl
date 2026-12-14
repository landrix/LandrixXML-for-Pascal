<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:map="http://www.w3.org/2005/xpath-functions/map">
  <xsl:template match="/">
    <xsl:variable name="m" as="map(xs:string, xs:integer)" select="map:put(map{'a': 1}, 'b', 'x')"/>
    <out><xsl:value-of select="map:size($m)"/></out>
  </xsl:template>
</xsl:stylesheet>
