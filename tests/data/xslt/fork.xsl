<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:fork without streaming: its xsl:sequence instructions in order,
     xsl:fallback ignored; or one xsl:for-each-group -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <out><xsl:fork>
        <xsl:fallback><never/></xsl:fallback>
        <xsl:sequence select="1, 2"/>
        <xsl:sequence select="'b'"/>
        <xsl:fallback><never/></xsl:fallback>
      </xsl:fork><g><xsl:fork>
        <xsl:for-each-group select="'a', 'b', 'a'" group-by=".">
          <xsl:value-of select="current-grouping-key(), count(current-group())"/>
        </xsl:for-each-group>
      </xsl:fork></g></out>
  </xsl:template>
</xsl:stylesheet>
