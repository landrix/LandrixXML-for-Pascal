<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:key name="k" match="i" use="@k"/>
  <xsl:template match="/">
    <out a="{[5, 6]}" b="{[]}">
      <v><xsl:value-of select="[5, 6]"/></v>
      <w><xsl:value-of select="[[7], 8]"/></w>
      <k><xsl:value-of select="key('k', [6, 5])"/></k>
      <n><xsl:value-of select="format-number([1.5], '0.00')"/></n>
      <s><xsl:value-of select="concat([5], 'x')"/></s>
      <p><xsl:value-of select="[2] + 1"/></p>
    </out>
  </xsl:template>
</xsl:stylesheet>
