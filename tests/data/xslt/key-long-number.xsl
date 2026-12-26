<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
  <!-- xsl:key with integers and decimals of more digits than an
    xs:double keeps: two of them are equal only exactly, a double is equal to
    each that gives it -->
  <xsl:output omit-xml-declaration="yes" indent="no"/>
  <xsl:key name="i" match="id" use="xs:integer(.)"/>
  <xsl:key name="d" match="id" use="xs:decimal(.)"/>
  <xsl:key name="n" match="id" use="number(.)"/>
  <xsl:key name="m" match="id" use="xs:integer(.), number(.)"/>
  <xsl:key name="c" match="id" composite="yes" use="xs:integer(.), string(@t)"/>
  <xsl:template match="/">
    <o>
      <integer><xsl:value-of select="key('i', 173500538500000030)"/></integer>
      <decimal><xsl:value-of select="key('d', 173500538500000030)"/></decimal>
      <untyped><xsl:value-of select="key('i', /p/id[3])"/></untyped>
      <composite><xsl:value-of select="key('c', (173500538500000030, 'b'))"/></composite>
      <both><xsl:value-of select="key('i', (173500538500000030, 173500538500000023, 173500538500000030))"/></both>
      <short><xsl:value-of select="key('i', 42), key('i', 42.0), key('i', 42e0), key('n', 42), key('m', 42)"/></short>
      <none><xsl:value-of select="count(key('i', 173500538500000031))"/></none>
      <double><xsl:value-of select="count(key('i', 173500538500000030e0))"/></double>
      <doubles><xsl:value-of select="count(key('n', 173500538500000030))"/></doubles>
    </o>
  </xsl:template>
</xsl:stylesheet>
