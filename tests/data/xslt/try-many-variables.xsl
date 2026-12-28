<?xml version="1.0" encoding="UTF-8"?>
<!-- many variables in one template (those of xsl:catch included): each
     reference finds the binding in scope, also where a later one of the
     same name hides it -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:err="http://www.w3.org/2005/xqt-errors"
    exclude-result-prefixes="xs err">
  <xsl:variable name="x" select="100"/>
  <xsl:template match="/">
    <out>
      <xsl:try>
        <xsl:variable name="x" select="$x + 0"/>
        <xsl:sequence select="$x, error(xs:QName('e0'))"/>
        <xsl:catch>
          <xsl:variable name="y" select="local-name-from-QName($err:code)"/>
          <e n="{$y}" x="{$x}"/>
        </xsl:catch>
      </xsl:try>
      <xsl:variable name="x" select="$x + 1"/>
      <xsl:try>
        <xsl:variable name="x" select="$x + 1"/>
        <xsl:sequence select="$x, error(xs:QName('e1'))"/>
        <xsl:catch>
          <xsl:variable name="y" select="local-name-from-QName($err:code)"/>
          <e n="{$y}" x="{$x}"/>
        </xsl:catch>
      </xsl:try>
      <xsl:variable name="x" select="$x + 1"/>
      <xsl:try>
        <xsl:variable name="x" select="$x + 2"/>
        <xsl:sequence select="$x, error(xs:QName('e2'))"/>
        <xsl:catch>
          <xsl:variable name="y" select="local-name-from-QName($err:code)"/>
          <e n="{$y}" x="{$x}"/>
        </xsl:catch>
      </xsl:try>
      <xsl:variable name="x" select="$x + 1"/>
      <xsl:try>
        <xsl:variable name="x" select="$x + 3"/>
        <xsl:sequence select="$x, error(xs:QName('e3'))"/>
        <xsl:catch>
          <xsl:variable name="y" select="local-name-from-QName($err:code)"/>
          <e n="{$y}" x="{$x}"/>
        </xsl:catch>
      </xsl:try>
      <xsl:variable name="x" select="$x + 1"/>
      <xsl:try>
        <xsl:variable name="x" select="$x + 4"/>
        <xsl:sequence select="$x, error(xs:QName('e4'))"/>
        <xsl:catch>
          <xsl:variable name="y" select="local-name-from-QName($err:code)"/>
          <e n="{$y}" x="{$x}"/>
        </xsl:catch>
      </xsl:try>
      <xsl:variable name="x" select="$x + 1"/>
      <xsl:try>
        <xsl:variable name="x" select="$x + 5"/>
        <xsl:sequence select="$x, error(xs:QName('e5'))"/>
        <xsl:catch>
          <xsl:variable name="y" select="local-name-from-QName($err:code)"/>
          <e n="{$y}" x="{$x}"/>
        </xsl:catch>
      </xsl:try>
      <xsl:variable name="x" select="$x + 1"/>
      <xsl:try>
        <xsl:variable name="x" select="$x + 6"/>
        <xsl:sequence select="$x, error(xs:QName('e6'))"/>
        <xsl:catch>
          <xsl:variable name="y" select="local-name-from-QName($err:code)"/>
          <e n="{$y}" x="{$x}"/>
        </xsl:catch>
      </xsl:try>
      <xsl:variable name="x" select="$x + 1"/>
      <xsl:try>
        <xsl:variable name="x" select="$x + 7"/>
        <xsl:sequence select="$x, error(xs:QName('e7'))"/>
        <xsl:catch>
          <xsl:variable name="y" select="local-name-from-QName($err:code)"/>
          <e n="{$y}" x="{$x}"/>
        </xsl:catch>
      </xsl:try>
      <xsl:variable name="x" select="$x + 1"/>
      <xsl:try>
        <xsl:variable name="x" select="$x + 8"/>
        <xsl:sequence select="$x, error(xs:QName('e8'))"/>
        <xsl:catch>
          <xsl:variable name="y" select="local-name-from-QName($err:code)"/>
          <e n="{$y}" x="{$x}"/>
        </xsl:catch>
      </xsl:try>
      <xsl:variable name="x" select="$x + 1"/>
      <xsl:try>
        <xsl:variable name="x" select="$x + 9"/>
        <xsl:sequence select="$x, error(xs:QName('e9'))"/>
        <xsl:catch>
          <xsl:variable name="y" select="local-name-from-QName($err:code)"/>
          <e n="{$y}" x="{$x}"/>
        </xsl:catch>
      </xsl:try>
      <xsl:variable name="x" select="$x + 1"/>
      <xsl:try>
        <xsl:variable name="x" select="$x + 10"/>
        <xsl:sequence select="$x, error(xs:QName('e10'))"/>
        <xsl:catch>
          <xsl:variable name="y" select="local-name-from-QName($err:code)"/>
          <e n="{$y}" x="{$x}"/>
        </xsl:catch>
      </xsl:try>
      <xsl:variable name="x" select="$x + 1"/>
      <xsl:try>
        <xsl:variable name="x" select="$x + 11"/>
        <xsl:sequence select="$x, error(xs:QName('e11'))"/>
        <xsl:catch>
          <xsl:variable name="y" select="local-name-from-QName($err:code)"/>
          <e n="{$y}" x="{$x}"/>
        </xsl:catch>
      </xsl:try>
      <xsl:variable name="x" select="$x + 1"/>
      <last x="{$x}"/>
    </out>
  </xsl:template>
</xsl:stylesheet>
