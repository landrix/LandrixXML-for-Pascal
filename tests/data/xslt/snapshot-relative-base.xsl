<?xml version="1.0" encoding="UTF-8"?>
<!-- snapshot() (XSLT 3.0 18.4) of a node under a relative xml:base: the
     copies keep the base URIs of the originals (Saxon difference
     snapshot-relative-base: Saxon applies the relative xml:base twice;
     our result in snapshot-relative-base.ours) -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <out orig="{base-uri(/doc/f)}" f="{base-uri(snapshot(/doc/f))}"
         g="{base-uri(snapshot(/doc/f/g))}"/>
  </xsl:template>
</xsl:stylesheet>
