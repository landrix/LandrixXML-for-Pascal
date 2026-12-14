<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema">
  <xsl:param name="p" as="map(xs:integer, item())" select="map{1: ()}"/>
  <xsl:template match="/">
    <out><xsl:value-of select="count($p?1)"/></out>
  </xsl:template>
</xsl:stylesheet>
